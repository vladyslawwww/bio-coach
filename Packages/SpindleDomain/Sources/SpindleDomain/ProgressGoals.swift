/// Optional targets explicitly chosen by the user. An empty value has no active goals.
public struct ProgressGoals: Codable, Equatable, Sendable {
    public let workoutDaysPerWeek: Int?
    public let weightChangeKgPerWeek: Double?

    public init(workoutDaysPerWeek: Int? = nil, weightChangeKgPerWeek: Double? = nil) {
        self.workoutDaysPerWeek = workoutDaysPerWeek
        self.weightChangeKgPerWeek = weightChangeKgPerWeek
    }

    public var isValid: Bool {
        (workoutDaysPerWeek.map { (1 ... 7).contains($0) } ?? true)
            && (weightChangeKgPerWeek.map { (-2.0 ... 2.0).contains($0) } ?? true)
    }
}
