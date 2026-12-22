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

public struct StarterWeekGenerator: Sendable {
    public init() {}

    public func generate(answers: [IntakeQuestion: String]) throws -> StarterWeek {
        guard IntakeQuestion.allCases.allSatisfy({
            !(answers[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            throw IntakeDraftStoreError.incompleteAnswers
        }

        let schedule = normalized(answers[.schedule] ?? "")
        let days = scheduledDays(in: schedule)
        let desiredCount = sessionCount(in: schedule)
        let count = min(max(days.isEmpty ? desiredCount : min(days.count, desiredCount), 1), 4)
        let sessionDays = Array((days + defaultDays).prefix(count))
        let equipment = normalized(answers[.equipment] ?? "")
        let goal = normalized(answers[.goals] ?? "")
        let constraint = normalized(answers[.constraints] ?? "")
        let exercises = exerciseChoices(equipment: equipment, goal: goal, constraint: constraint)

        let sessions = sessionDays.enumerated().map { index, day in
            let exercise = exercises[index % exercises.count]
            return StarterWeekSession(
                id: index,
                dayLabel: day,
                focus: index.isMultiple(of: 2) ? "Full body · strength" : "Full body · practice",
                exerciseName: exercise,
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            )
        }
        return StarterWeek(sessions: sessions)
    }

    private var defaultDays: [String] {
        ["Monday", "Thursday", "Saturday", "Tuesday"]
    }

    private func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private func scheduledDays(in schedule: String) -> [String] {
        let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return weekdays.filter { schedule.contains($0.lowercased()) }
    }

    private func sessionCount(in schedule: String) -> Int {
        let digits = schedule.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first
        if let digits {
            return min(max(digits, 1), 4)
        }
        if schedule.contains("four") {
            return 4
        }
        if schedule.contains("three") {
            return 3
        }
        if schedule.contains("two") || schedule.contains("twice") {
            return 2
        }
        if schedule.contains("once") || schedule.contains("one day") {
            return 1
        }
        return 2
    }

    private func exerciseChoices(equipment: String, goal: String, constraint: String) -> [String] {
        let noImpact = constraint.contains("no jump") || constraint.contains("impact")
        if equipment.contains("dumbbell") || equipment.contains("kettlebell") {
            return goal.contains("strength") ? ["Goblet Squat", "Dumbbell Row"] : [
                "Dumbbell Squat",
                "Dumbbell Row",
            ]
        }
        if equipment.contains("band") {
            return ["Band Squat", "Band Row"]
        }
        if equipment.contains("machine") || equipment.contains("gym") {
            return ["Leg Press", "Seated Row"]
        }
        return noImpact ? ["Bodyweight Squat", "Wall Push-Up"] : ["Bodyweight Squat", "Incline Push-Up"]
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
