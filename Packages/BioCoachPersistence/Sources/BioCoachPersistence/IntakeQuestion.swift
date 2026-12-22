public enum IntakeQuestion: String, CaseIterable, Codable, Sendable, Identifiable {
    case goals
    case schedule
    case equipment
    case constraints
    case currentTraining
    case eatingHabits
    case sleep
    case supplements
    case recurringObstacles

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .goals: "Goals"
        case .schedule: "Schedule"
        case .equipment: "Equipment"
        case .constraints: "Constraints"
        case .currentTraining: "Current training"
        case .eatingHabits: "Eating habits"
        case .sleep: "Sleep"
        case .supplements: "Supplements"
        case .recurringObstacles: "Recurring obstacles"
        }
    }

    public var prompt: String {
        switch self {
        case .goals: "What would you like to focus on?"
        case .schedule: "When could training fit into your week?"
        case .equipment: "What equipment can you use?"
        case .constraints: "What should your plan work around?"
        case .currentTraining: "What does your training look like now?"
        case .eatingHabits: "What would be useful for your coach to know about eating?"
        case .sleep: "How has sleep been for you lately?"
        case .supplements: "Do you currently use any supplements?"
        case .recurringObstacles: "What tends to get in the way of your routine?"
        }
    }
}
