public import Foundation

/// Proven science-based hypertrophy training split templates.
public enum MesocycleSplitTemplate: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case fullBody3x
    case upperLower4x
    case upperLowerArms5x
    case pushPullLegs6x
    case adhdMVS3x

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .fullBody3x: "Full Body 3x"
        case .upperLower4x: "Upper / Lower 4x"
        case .upperLowerArms5x: "Upper / Lower + Arms 5x"
        case .pushPullLegs6x: "Push / Pull / Legs 6x"
        case .adhdMVS3x: "ADHD 3-Day MVS Hypertrophy"
        }
    }

    public var daysPerWeek: Int {
        switch self {
        case .fullBody3x, .adhdMVS3x: 3
        case .upperLower4x: 4
        case .upperLowerArms5x: 5
        case .pushPullLegs6x: 6
        }
    }
}

/// One exercise slot inside a planned mesocycle training day.
public struct PlannedExerciseSlot: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let exerciseID: String
    public let exerciseName: String
    public let primaryMuscle: MuscleGroup
    public let targetSets: Int
    public let minReps: Int
    public let maxReps: Int
    public let targetRIR: Int
    /// Priority rank (1 = core lift kept in ADHD MVS compression, 3 = accessory).
    public let priority: Int
    public let preferredTechnique: SetTechnique

    public init(
        id: String,
        exerciseID: String,
        exerciseName: String,
        primaryMuscle: MuscleGroup,
        targetSets: Int,
        minReps: Int,
        maxReps: Int,
        targetRIR: Int,
        priority: Int = 2,
        preferredTechnique: SetTechnique = .straight
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.primaryMuscle = primaryMuscle
        self.targetSets = max(1, targetSets)
        self.minReps = max(1, minReps)
        self.maxReps = max(self.minReps, maxReps)
        self.targetRIR = min(max(targetRIR, 0), 5)
        self.priority = min(max(priority, 1), 3)
        self.preferredTechnique = preferredTechnique
    }
}

/// One training day in a weekly microcycle.
public struct MesocycleDay: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let dayIndex: Int
    public let title: String
    public let slots: [PlannedExerciseSlot]

    public init(id: String, dayIndex: Int, title: String, slots: [PlannedExerciseSlot]) {
        self.id = id
        self.dayIndex = max(0, dayIndex)
        self.title = title
        self.slots = slots
    }

    public var totalTargetSets: Int {
        slots.reduce(0) { $0 + $1.targetSets }
    }
}

/// Multi-week hypertrophy mesocycle plan with RIR wave and deload scheduling.
public struct MesocyclePlan: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let template: MesocycleSplitTemplate
    public let totalWeeks: Int
    public let currentWeek: Int
    public let nextDayIndex: Int
    public let focusMuscles: [MuscleGroup]
    public let days: [MesocycleDay]
    public let createdAt: Date
    public let earlyDeloadTriggered: Bool
    /// Saved accumulation targets before an early deload so post-deload weeks resume cleanly.
    public let preDeloadDays: [MesocycleDay]?
    /// True once the final scheduled deload week has been completed.
    public let isCompleted: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case template
        case totalWeeks
        case currentWeek
        case nextDayIndex
        case focusMuscles
        case days
        case createdAt
        case earlyDeloadTriggered
        case preDeloadDays
        case isCompleted
    }

    public init(
        id: UUID = UUID(),
        name: String,
        template: MesocycleSplitTemplate,
        totalWeeks: Int = 5,
        currentWeek: Int = 1,
        nextDayIndex: Int = 0,
        focusMuscles: [MuscleGroup] = [],
        days: [MesocycleDay],
        createdAt: Date,
        earlyDeloadTriggered: Bool = false,
        preDeloadDays: [MesocycleDay]? = nil,
        isCompleted: Bool = false
    ) {
        let clampedTotal = min(max(totalWeeks, 4), 8)
        let clampedWeek = min(max(currentWeek, 1), clampedTotal)
        self.id = id
        self.name = name
        self.template = template
        self.totalWeeks = clampedTotal
        self.currentWeek = clampedWeek
        self.nextDayIndex = days.isEmpty ? 0 : abs(nextDayIndex) % days.count
        self.focusMuscles = focusMuscles
        self.days = days
        self.createdAt = createdAt
        self.earlyDeloadTriggered = earlyDeloadTriggered
        self.preDeloadDays = preDeloadDays
        self.isCompleted = isCompleted
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(UUID.self, forKey: .id),
            name: container.decode(String.self, forKey: .name),
            template: container.decode(MesocycleSplitTemplate.self, forKey: .template),
            totalWeeks: container.decode(Int.self, forKey: .totalWeeks),
            currentWeek: container.decode(Int.self, forKey: .currentWeek),
            nextDayIndex: container.decode(Int.self, forKey: .nextDayIndex),
            focusMuscles: container.decode([MuscleGroup].self, forKey: .focusMuscles),
            days: container.decode([MesocycleDay].self, forKey: .days),
            createdAt: container.decode(Date.self, forKey: .createdAt),
            earlyDeloadTriggered: container
                .decodeIfPresent(Bool.self, forKey: .earlyDeloadTriggered) ?? false,
            preDeloadDays: container.decodeIfPresent([MesocycleDay].self, forKey: .preDeloadDays),
            isCompleted: container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        )
    }

    public var isDeloadWeek: Bool {
        earlyDeloadTriggered || currentWeek >= totalWeeks
    }

    public var targetRIR: Int {
        MesocycleEngine.targetRIR(
            week: currentWeek,
            totalWeeks: totalWeeks,
            isEarlyDeload: earlyDeloadTriggered
        )
    }

    public var nextDay: MesocycleDay? {
        guard days.indices.contains(nextDayIndex) else {
            return days.first
        }
        return days[nextDayIndex]
    }
}
