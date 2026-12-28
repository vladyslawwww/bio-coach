public import BioCoachDomain
public import Foundation

public struct StarterWeekSession: Codable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let dayLabel: String
    public let focus: String
    public let exerciseName: String
    public let target: TrainingSetTarget

    public init(id: Int, dayLabel: String, focus: String, exerciseName: String, target: TrainingSetTarget) {
        self.id = id
        self.dayLabel = dayLabel
        self.focus = focus
        self.exerciseName = exerciseName
        self.target = target
    }

    public var recommendation: TrainingRecommendation {
        TrainingRecommendation(
            exerciseName: exerciseName,
            action: .calibrate,
            target: target,
            explanation: "Starter session based on your saved intake answers.",
            basedOnSessionCount: 0
        )
    }
}

/// A deterministic first-week plan derived from a user's saved intake answers.
public struct StarterWeek: Codable, Equatable, Sendable {
    public let reservationID: UUID?
    public let label: String
    public let sessions: [StarterWeekSession]

    public init(
        reservationID: UUID? = UUID(),
        label: String = "Starter week",
        sessions: [StarterWeekSession]
    ) {
        self.reservationID = reservationID
        self.label = label
        self.sessions = sessions
    }

    public var nextSession: StarterWeekSession? {
        sessions.first
    }
}

public protocol StarterWeekRepositoryProtocol: Sendable {
    func save(_ week: StarterWeek, profileID: String) async throws
    func load(profileID: String) async throws -> StarterWeek?
}

public actor InMemoryStarterWeekRepository: StarterWeekRepositoryProtocol {
    private var weeks: [String: StarterWeek] = [:]

    public init() {}

    public func save(_ week: StarterWeek, profileID: String) throws {
        weeks[profileID] = week
    }

    public func load(profileID: String) throws -> StarterWeek? {
        weeks[profileID]
    }
}

public actor FileStarterWeekRepository: StarterWeekRepositoryProtocol {
    private struct Archive: Codable {
        var weeks: [String: StarterWeek]
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public static var local: FileStarterWeekRepository {
        FileStarterWeekRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/starter-weeks.json")
        )
    }

    public func save(_ week: StarterWeek, profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        let current = try read()
        var updated = current
        updated[profileID] = week
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(Archive(weeks: updated))
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public func load(profileID: String) throws -> StarterWeek? {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        return try read()[profileID]
    }

    private func read() throws -> [String: StarterWeek] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        return try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file)).weeks
    }
}
