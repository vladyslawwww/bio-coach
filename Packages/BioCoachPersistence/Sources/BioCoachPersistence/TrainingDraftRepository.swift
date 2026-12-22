public import BioCoachDomain
public import Foundation

/// Snapshot needed to reopen an active training session after the app is dismissed.
public struct TrainingDraftSnapshot: Codable, Equatable, Sendable {
    public let draft: TrainingDraftState
    public let restTimer: RestTimer?
    public let sessionID: UUID
    public let startedAt: Date

    public init(draft: TrainingDraftState, restTimer: RestTimer?, sessionID: UUID, startedAt: Date) {
        self.draft = draft
        self.restTimer = restTimer
        self.sessionID = sessionID
        self.startedAt = startedAt
    }
}

/// Local persistence seam for the one active manual training draft.
@MainActor
public protocol TrainingDraftRepositoryProtocol: Sendable {
    func load() throws -> TrainingDraftSnapshot?
    func save(_ snapshot: TrainingDraftSnapshot) throws
    func clear() throws
}

@MainActor
public final class InMemoryTrainingDraftRepository: TrainingDraftRepositoryProtocol {
    private var snapshot: TrainingDraftSnapshot?

    public init(snapshot: TrainingDraftSnapshot? = nil) {
        self.snapshot = snapshot
    }

    public func load() throws -> TrainingDraftSnapshot? {
        snapshot
    }

    public func save(_ snapshot: TrainingDraftSnapshot) throws {
        self.snapshot = snapshot
    }

    public func clear() throws {
        snapshot = nil
    }
}

/// File-backed active draft storage. The atomic write keeps dismiss/relaunch state complete.
@MainActor
public struct FileTrainingDraftRepository: TrainingDraftRepositoryProtocol {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func load() throws -> TrainingDraftSnapshot? {
        do {
            return try JSONDecoder().decode(TrainingDraftSnapshot.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    public func save(_ snapshot: TrainingDraftSnapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public func clear() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}
