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
    case preferredName
    case age
    case work
    case lifestyle
    case healthConditions

    public var id: String {
        rawValue
    }

    var isOptionalProfileQuestion: Bool {
        [.preferredName, .age, .work, .lifestyle, .healthConditions].contains(self)
    }

    public var title: String {
        switch self {
        case .preferredName: "Preferred name"
        case .age: "Age"
        case .work: "Work"
        case .lifestyle: "Lifestyle"
        case .healthConditions: "Illnesses & conditions"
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
        case .healthConditions:
            "What health conditions or illnesses, such as ADHD, should Coach keep in mind?"
        case .preferredName: "What should Coach call you?"
        case .age: "How old are you, in years?"
        case .work: "What is your job? Where do you work, and how much of the day do you sit or move?"
        case .lifestyle: "Share diet preferences and how often you use alcohol, nicotine, or other drugs."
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
