public import Foundation

/// Result of handing one envelope to the transport.
public enum WatchTransferOutcome: Equatable, Sendable {
    /// iPhone acknowledged ingestion (live reply).
    case delivered
    /// Queued with the system for guaranteed delivery; the iPhone receipt arrives later.
    case queued
}

public enum WatchTransferError: Error, Equatable, Sendable {
    case sessionNotActivated
    case counterpartUnavailable
    case rejectedByReceiver(String)
}

/// Sender-side transport boundary. `WatchConnectivityTransport` implements it on device;
/// tests use deterministic fakes so no radio or live session is needed.
public protocol WatchSessionTransportProtocol: Sendable {
    func send(_ envelope: WatchSessionEnvelope) async throws -> WatchTransferOutcome
}

public struct WatchFlushReport: Equatable, Sendable {
    public var delivered: [UUID] = []
    public var queued: [UUID] = []
    public var failed: [UUID] = []

    public init(delivered: [UUID] = [], queued: [UUID] = [], failed: [UUID] = []) {
        self.delivered = delivered
        self.queued = queued
        self.failed = failed
    }
}

/// Durable outbox of completed sessions. Entries are keyed by the stable session ID, so enqueueing,
/// retrying, or re-flushing the same session never produces a second entry. The receiver also
/// de-duplicates, which makes at-least-once delivery effectively exactly-once.
public actor WatchSessionOutbox {
    private let store: any WatchPendingStoreProtocol
    private let transport: any WatchSessionTransportProtocol
    private var isFlushing = false

    public init(store: any WatchPendingStoreProtocol, transport: any WatchSessionTransportProtocol) {
        self.store = store
        self.transport = transport
    }

    public func entries() async throws -> [WatchOutboxEntry] {
        try await store.loadOutbox()
    }

    /// Adds or replaces a not-yet-queued entry. A session already handed to the system is left untouched.
    public func enqueue(_ envelope: WatchSessionEnvelope) async throws {
        var entries = try await store.loadOutbox()
        if let index = entries.firstIndex(where: { $0.id == envelope.id }) {
            guard entries[index].state == .pending else { return }
            entries[index] = WatchOutboxEntry(envelope: envelope)
        } else {
            entries.append(WatchOutboxEntry(envelope: envelope))
        }
        try await store.saveOutbox(entries)
    }

    /// Tries every `.pending` entry once. Failures stay pending for the next reconnect.
    @discardableResult
    public func flush(now: Date) async throws -> WatchFlushReport {
        guard !isFlushing else { return WatchFlushReport() }
        isFlushing = true
        defer { isFlushing = false }

        var report = WatchFlushReport()
        let pendingIDs = try await store.loadOutbox().filter { $0.state == .pending }.map(\.id)
        for id in pendingIDs {
            var entries = try await store.loadOutbox()
            guard
                let index = entries.firstIndex(where: { $0.id == id }),
                entries[index].state == .pending
            else {
                continue
            }
            entries[index].attempts += 1
            entries[index].lastAttemptAt = now
            let envelope = entries[index].envelope
            do {
                switch try await transport.send(envelope) {
                case .delivered:
                    entries.remove(at: index)
                    report.delivered.append(id)
                case .queued:
                    entries[index].state = .queuedWithSystem
                    report.queued.append(id)
                }
            } catch {
                report.failed.append(id)
            }
            try await store.saveOutbox(merged(entries, replacing: id))
        }
        return report
    }

    /// iPhone receipt arrived (accepted or duplicate): the session is safe, drop it.
    public func markDelivered(sessionID: UUID) async throws {
        let entries = try await store.loadOutbox().filter { $0.id != sessionID }
        try await store.saveOutbox(entries)
    }

    /// System reported a failed transfer: make it eligible for the next flush.
    public func markFailed(sessionID: UUID) async throws {
        var entries = try await store.loadOutbox()
        guard let index = entries.firstIndex(where: { $0.id == sessionID }) else { return }
        entries[index].state = .pending
        try await store.saveOutbox(entries)
    }

    /// On launch or reconnect: re-arm entries stuck in the system queue with no receipt.
    /// Safe to repeat because the receiver de-duplicates by session ID.
    public func requeueStale(olderThan cutoff: Date) async throws {
        var entries = try await store.loadOutbox()
        for index in entries.indices where entries[index].state == .queuedWithSystem {
            if let last = entries[index].lastAttemptAt, last <= cutoff {
                entries[index].state = .pending
            }
        }
        try await store.saveOutbox(entries)
    }

    /// Reverse state: pull a not-yet-queued session back for editing.
    public func takeForReopening(sessionID: UUID) async throws -> WatchSessionEnvelope {
        var entries = try await store.loadOutbox()
        guard
            let index = entries.firstIndex(where: { $0.id == sessionID }),
            entries[index].state == .pending
        else {
            throw WatchCaptureError.entryNotReopenable(sessionID)
        }
        let envelope = entries.remove(at: index).envelope
        try await store.saveOutbox(entries)
        return envelope
    }

    /// Keeps the freshly updated entry while preserving changes written concurrently (e.g. receipts).
    private func merged(
        _ updated: [WatchOutboxEntry],
        replacing id: UUID
    ) async throws -> [WatchOutboxEntry] {
        let latest = try await store.loadOutbox()
        let updatedEntry = updated.first { $0.id == id }
        var result = latest.filter { $0.id != id }
        if let updatedEntry, latest.contains(where: { $0.id == id }) {
            result.append(updatedEntry)
        }
        return result.sorted { $0.envelope.completedAt < $1.envelope.completedAt }
    }
}

/// Owns the Watch capture lifecycle: resume draft, add/edit/delete sets, finish into the outbox.
public actor WatchSessionRecorder {
    private let store: any WatchPendingStoreProtocol
    private let outbox: WatchSessionOutbox
    private let clock: @Sendable () -> Date

    public init(
        store: any WatchPendingStoreProtocol,
        outbox: WatchSessionOutbox,
        clock: @escaping @Sendable () -> Date
    ) {
        self.store = store
        self.outbox = outbox
        self.clock = clock
    }

    public func currentDraft() async throws -> WatchSessionDraft? {
        try await store.loadDraft()
    }

    /// Resumes an existing draft or starts a new one. Draft IDs are stable across relaunches.
    @discardableResult
    public func startSession(
        id: UUID = UUID(),
        isMinimumViableSession: Bool = false
    ) async throws -> WatchSessionDraft {
        if let existing = try await store.loadDraft() {
            return existing
        }
        let draft = WatchSessionDraft(
            id: id,
            startedAt: clock(),
            isMinimumViableSession: isMinimumViableSession
        )
        try await store.saveDraft(draft)
        return draft
    }

    @discardableResult
    public func addSet(_ input: WatchSetInput, id: UUID = UUID()) async throws -> WatchSessionDraft {
        var draft = try await requireDraft()
        try draft.addSet(input, id: id)
        try await store.saveDraft(draft)
        return draft
    }

    @discardableResult
    public func updateSet(id: UUID, with input: WatchSetInput) async throws -> WatchSessionDraft {
        var draft = try await requireDraft()
        try draft.updateSet(id: id, with: input)
        try await store.saveDraft(draft)
        return draft
    }

    @discardableResult
    public func deleteSet(id: UUID) async throws -> WatchSessionDraft {
        var draft = try await requireDraft()
        try draft.deleteSet(id: id)
        try await store.saveDraft(draft)
        return draft
    }

    public func discardDraft() async throws {
        try await store.clearDraft()
    }

    /// Persists the completed session to the outbox before clearing the draft so a crash between the
    /// two steps never loses data. Callers flush the outbox separately so transport failures never mask a
    /// saved session.
    @discardableResult
    public func finishSession() async throws -> WatchSessionEnvelope {
        let draft = try await requireDraft()
        let now = clock()
        let envelope = try draft.completed(endedAt: now)
        try await outbox.enqueue(envelope)
        try await store.clearDraft()
        return envelope
    }

    /// Undo finish while the session has not been handed to the system queue.
    @discardableResult
    public func reopenSession(sessionID: UUID) async throws -> WatchSessionDraft {
        let envelope = try await outbox.takeForReopening(sessionID: sessionID)
        let draft = WatchSessionDraft(
            id: envelope.session.id,
            startedAt: envelope.session.startedAt,
            isMinimumViableSession: envelope.session.isMinimumViableSession,
            sets: envelope.session.sets
        )
        try await store.saveDraft(draft)
        return draft
    }

    private func requireDraft() async throws -> WatchSessionDraft {
        guard let draft = try await store.loadDraft() else {
            throw WatchCaptureError.noActiveDraft
        }
        return draft
    }
}
