public import Foundation

/// Where an outbox entry is in its delivery lifecycle.
public enum WatchOutboxState: String, Codable, Equatable, Sendable {
    /// Never handed to the system, or handed back for retry.
    case pending
    /// Handed to a guaranteed-delivery queue; waiting for an iPhone receipt.
    case queuedWithSystem
}

/// A completed session waiting for iPhone acknowledgement.
public struct WatchOutboxEntry: Codable, Equatable, Sendable, Identifiable {
    public let envelope: WatchSessionEnvelope
    public var state: WatchOutboxState
    public var attempts: Int
    public var lastAttemptAt: Date?

    public var id: UUID {
        envelope.id
    }

    public init(
        envelope: WatchSessionEnvelope,
        state: WatchOutboxState = .pending,
        attempts: Int = 0,
        lastAttemptAt: Date? = nil
    ) {
        self.envelope = envelope
        self.state = state
        self.attempts = attempts
        self.lastAttemptAt = lastAttemptAt
    }
}

/// Local persistence for the active draft and un-acknowledged sessions. Fakes keep tests off disk.
public protocol WatchPendingStoreProtocol: Sendable {
    func loadDraft() async throws -> WatchSessionDraft?
    func saveDraft(_ draft: WatchSessionDraft) async throws
    func clearDraft() async throws
    func loadOutbox() async throws -> [WatchOutboxEntry]
    func saveOutbox(_ entries: [WatchOutboxEntry]) async throws
}

/// Deterministic in-memory store for tests and previews.
public actor InMemoryWatchPendingStore: WatchPendingStoreProtocol {
    private var draft: WatchSessionDraft?
    private var outbox: [WatchOutboxEntry] = []

    public init() {}

    public func loadDraft() async throws -> WatchSessionDraft? {
        draft
    }

    public func saveDraft(_ draft: WatchSessionDraft) async throws {
        self.draft = draft
    }

    public func clearDraft() async throws {
        draft = nil
    }

    public func loadOutbox() async throws -> [WatchOutboxEntry] {
        outbox
    }

    public func saveOutbox(_ entries: [WatchOutboxEntry]) async throws {
        outbox = entries
    }
}

/// JSON-file store inside a caller-provided directory (the Watch app passes Application Support).
/// Writes are atomic so a crash mid-save leaves the previous complete file.
public actor FileWatchPendingStore: WatchPendingStoreProtocol {
    private let directory: URL
    private let draftURL: URL
    private let outboxURL: URL

    public init(directory: URL) {
        self.directory = directory
        draftURL = directory.appendingPathComponent("watch-draft.json")
        outboxURL = directory.appendingPathComponent("watch-outbox.json")
    }

    public func loadDraft() async throws -> WatchSessionDraft? {
        guard FileManager.default.fileExists(atPath: draftURL.path) else { return nil }
        return try JSONDecoder().decode(WatchSessionDraft.self, from: Data(contentsOf: draftURL))
    }

    public func saveDraft(_ draft: WatchSessionDraft) async throws {
        try ensureDirectory()
        try JSONEncoder().encode(draft).write(to: draftURL, options: .atomic)
    }

    public func clearDraft() async throws {
        guard FileManager.default.fileExists(atPath: draftURL.path) else { return }
        try FileManager.default.removeItem(at: draftURL)
    }

    public func loadOutbox() async throws -> [WatchOutboxEntry] {
        guard FileManager.default.fileExists(atPath: outboxURL.path) else { return [] }
        return try JSONDecoder().decode([WatchOutboxEntry].self, from: Data(contentsOf: outboxURL))
    }

    public func saveOutbox(_ entries: [WatchOutboxEntry]) async throws {
        try ensureDirectory()
        try JSONEncoder().encode(entries).write(to: outboxURL, options: .atomic)
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}
