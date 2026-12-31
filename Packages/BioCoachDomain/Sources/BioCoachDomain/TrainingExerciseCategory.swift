public enum TrainingExerciseCategory: String, Codable, Equatable, Sendable, CaseIterable {
    case bodyweight
    case freeWeight
    case machine
    case resistanceBand

    public var title: String {
        switch self {
        case .bodyweight: "Bodyweight"
        case .freeWeight: "Free weights"
        case .machine: "Machine"
        case .resistanceBand: "Resistance bands"
        }
    }

    public init(equipment: EquipmentKind) {
        switch equipment {
        case .bodyweight: self = .bodyweight
        case .barbell, .dumbbell: self = .freeWeight
        case .cable, .machine, .smithMachine: self = .machine
        }
    }
}
