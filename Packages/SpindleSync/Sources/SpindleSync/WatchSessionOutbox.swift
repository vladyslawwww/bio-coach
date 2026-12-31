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
    private var isReopening = false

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
        guard !isFlushing, !isReopening else { return WatchFlushReport() }
        isFlushing = true
        defer { isFlushing = false }

        var report = WatchFlushReport()
        let draftID = try await store.loadDraft()?.id
        let pendingIDs = try await store.loadOutbox().filter { $0.state == .pending && $0.id != draftID }
            .map(\.id)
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
        try await removeEntry(sessionID: sessionID)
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

    /// Save the draft before removing its outbox entry so a failed write preserves the session.
    func reopen(sessionID: UUID) async throws -> WatchSessionDraft {
        guard !isFlushing, !isReopening else {
            throw WatchCaptureError.entryNotReopenable(sessionID)
        }
        isReopening = true
        defer { isReopening = false }

        let entries = try await store.loadOutbox()
        guard
            let entry = entries.first(where: { $0.id == sessionID && $0.state == .pending }),
            try await store.loadDraft() == nil
        else {
            throw WatchCaptureError.entryNotReopenable(sessionID)
        }
        let session = entry.envelope.session
        let draft = WatchSessionDraft(
            id: session.id,
            startedAt: session.startedAt,
            isMinimumViableSession: session.isMinimumViableSession,
            sets: session.sets
        )
        try await store.saveDraft(draft)
        try await removeEntry(sessionID: sessionID)
        return draft
    }

    func removeEntry(sessionID: UUID) async throws {
        var entries = try await store.loadOutbox()
        guard let index = entries.firstIndex(where: { $0.id == sessionID }) else { return }
        entries.remove(at: index)
        try await store.saveOutbox(entries)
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
