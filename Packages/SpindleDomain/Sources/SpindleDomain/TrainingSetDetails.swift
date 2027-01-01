/// Optional set observations and the physical setup used on a particular set.
public struct TrainingSetDetails: Codable, Equatable, Sendable {
    public let category: TrainingExerciseCategory?
    public let machineName: String?
    public let gymName: String?
    public let machineSettings: [String: String]?
    public let rpe: Int?
    public let tempo: String?
    public let side: String?
    public let restSeconds: Int?
    public let supersetGroup: String?
    public let pain: Int?

    public init(
        category: TrainingExerciseCategory? = nil,
        machineName: String? = nil,
        gymName: String? = nil,
        machineSettings: [String: String]? = nil,
        rpe: Int? = nil,
        tempo: String? = nil,
        side: String? = nil,
        restSeconds: Int? = nil,
        supersetGroup: String? = nil,
        pain: Int? = nil
    ) {
        self.category = category
        self.machineName = machineName
        self.gymName = gymName
        self.machineSettings = machineSettings
        self.rpe = rpe
        self.tempo = tempo
        self.side = side
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.pain = pain
    }

    public func validate() throws {
        for (field, value) in [("rpe", rpe), ("pain", pain)] {
            if let value, !(0 ... 10).contains(value) {
                throw DomainValidationError.outOfRange(field: field, value: value, min: 0, max: 10)
            }
        }
        if let restSeconds, !(0 ... 3600).contains(restSeconds) {
            throw DomainValidationError.outOfRange(
                field: "rest seconds",
                value: restSeconds,
                min: 0,
                max: 3600
            )
        }
    }
}
