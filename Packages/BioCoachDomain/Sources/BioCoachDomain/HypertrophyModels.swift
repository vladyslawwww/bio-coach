import Foundation

/// Hypertrophy set execution modifier tracked per logged set.
public enum SetTechnique: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case straight
    case myoRep
    case myoRepMatch
    case dropSet
    case lengthenedPartial
    case restPause

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .straight: "Straight"
        case .myoRep: "Myo-Rep"
        case .myoRepMatch: "Myo-Rep Match"
        case .dropSet: "Drop Set"
        case .lengthenedPartial: "Lengthened Partial"
        case .restPause: "Rest-Pause"
        }
    }

    /// Relative hypertrophic effective-set multiplier for weekly volume accounting.
    public var effectiveSetMultiplier: Double {
        switch self {
        case .straight: 1.0
        case .lengthenedPartial: 1.05
        case .myoRep, .dropSet, .restPause: 1.25
        case .myoRepMatch: 1.3
        }
    }
}

/// Equipment category driving load increment size and gym substitution filtering.
public enum EquipmentKind: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case barbell
    case dumbbell
    case cable
    case machine
    case smithMachine
    case bodyweight

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .cable: "Cable"
        case .machine: "Machine"
        case .smithMachine: "Smith Machine"
        case .bodyweight: "Bodyweight"
        }
    }

    /// Equipment-appropriate load progression step in kilograms.
    public var defaultLoadStepKg: Double {
        switch self {
        case .barbell, .machine, .smithMachine: 2.5
        case .dumbbell: 2.0
        case .cable: 1.25
        case .bodyweight: 0.0
        }
    }
}

/// Connective-tissue stress tier used when substituting exercises after joint pain.
public enum JointStressTier: Int, Codable, Equatable, Comparable, Sendable, CaseIterable {
    case low = 1
    case moderate = 2
    case high = 3

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var displayName: String {
        switch self {
        case .low: "Low joint stress"
        case .moderate: "Moderate joint stress"
        case .high: "High joint stress"
        }
    }
}

/// Curated science-based exercise definition with SFR and fractional muscle weights.
public struct ExerciseDefinition: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let primaryMuscle: MuscleGroup
    public let secondaryMuscles: [MuscleGroup]
    public let equipment: EquipmentKind
    /// Stimulus-to-Fatigue Ratio rating (1 = fatiguing, 5 = elite SFR).
    public let stimulusToFatigueRatio: Int
    public let jointStress: JointStressTier
    public let minReps: Int
    public let maxReps: Int
    public let cue: String

    public init(
        id: String,
        name: String,
        primaryMuscle: MuscleGroup,
        secondaryMuscles: [MuscleGroup] = [],
        equipment: EquipmentKind,
        stimulusToFatigueRatio: Int,
        jointStress: JointStressTier,
        minReps: Int,
        maxReps: Int,
        cue: String
    ) {
        self.id = id
        self.name = name
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.stimulusToFatigueRatio = min(max(stimulusToFatigueRatio, 1), 5)
        self.jointStress = jointStress
        self.minReps = max(1, minReps)
        self.maxReps = max(self.minReps, maxReps)
        self.cue = cue
    }
}
