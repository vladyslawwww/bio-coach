public import BioCoachDomain
public import Foundation

/// Atomically persists completed workouts on this device.
public actor FileWorkoutSessionRepository: WorkoutSessionRepositoryProtocol {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func upsert(_ session: WorkoutSession) throws {
        var sessions = try read()
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        try write(sessions)
    }

    public func fetch(id: UUID) throws -> WorkoutSession? {
        try read().first { $0.id == id }
    }

    public func fetchAll() throws -> [WorkoutSession] {
        try read().sorted(by: WorkoutSession.chronologicalOrder)
    }

    public func delete(id: UUID) throws {
        let sessions = try read()
        let remaining = sessions.filter { $0.id != id }
        if remaining.count != sessions.count {
            try write(remaining)
        }
    }

    public func applyBatch(upserts: [WorkoutSession], deleteIDs: [UUID]) throws {
        var sessions = try read()
        let affectedIDs = Set(upserts.map(\.id)).union(deleteIDs)
        sessions.removeAll { affectedIDs.contains($0.id) }
        sessions.append(contentsOf: upserts)
        try write(sessions)
    }

    private func read() throws -> [WorkoutSession] {
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode([WorkoutSession].self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    private func write(_ sessions: [WorkoutSession]) throws {
        let data = try JSONEncoder().encode(sessions)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
