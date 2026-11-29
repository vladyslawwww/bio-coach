public import Foundation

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

    @discardableResult
    public func finishSession() async throws -> WatchSessionEnvelope {
        let draft = try await requireDraft()
        let now = clock()
        let envelope = try draft.completed(endedAt: now)
        try await outbox.enqueue(envelope)
        try await store.clearDraft()
        return envelope
    }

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
