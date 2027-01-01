public import Foundation

/// Stable exercise identity for local training history.
public enum TrainingExerciseIdentity {
    /// Deterministic across launches and independent of display-name edits to equipment.
    public static func id(for exerciseName: String) -> String {
        exerciseName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.diacriticInsensitive, .caseInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: "-")
    }
}

/// Machine identity and editable, locally stored display details at one venue.
public struct GymMachineProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var description: String
    public var exerciseName: String
    /// Stable identity of the exercise. A different exercise gets a new identity.
    public var exerciseID: String?
    /// Exercises the same machine is also used for.
    public var otherExerciseNames: [String]?
    public var movementGroup: TrainingCoverageGroup
    /// Optional image bytes stored in the local venue preferences file.
    public var photoData: Data?
    public var settings: [String: String]?
    public var loadIncrementKg: Double?
    public var cableRatio: Double?

    public init(
        id: String,
        name: String,
        description: String = "",
        exerciseName: String,
        exerciseID: String? = nil,
        otherExerciseNames: [String]? = nil,
        movementGroup: TrainingCoverageGroup,
        photoData: Data? = nil,
        settings: [String: String]? = nil,
        loadIncrementKg: Double? = nil,
        cableRatio: Double? = nil
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.description = description
        self.exerciseName = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.exerciseID = exerciseID ?? Self.identity(ofExercise: exerciseName)
        let main = TrainingExerciseIdentity.id(for: exerciseName)
        let others = (otherExerciseNames ?? []).reduce(into: [String]()) { kept, name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let id = TrainingExerciseIdentity.id(for: trimmed)
            guard
                !id.isEmpty, id != main,
                !kept.contains(where: { TrainingExerciseIdentity.id(for: $0) == id })
            else { return }
            kept.append(trimmed)
        }
        self.otherExerciseNames = others.isEmpty ? nil : others
        self.movementGroup = movementGroup
        self.photoData = photoData
        self.settings = settings
        self.loadIncrementKg = loadIncrementKg
        self.cableRatio = cableRatio
    }

    /// An exercise this machine is used for.
    public struct Exercise: Codable, Equatable, Identifiable, Sendable {
        public let name: String
        public let id: String
    }

    /// Everything the machine is used for, main exercise first.
    public var exercises: [Exercise] {
        [mainExercise]
            + (otherExerciseNames ?? []).map { Exercise(name: $0, id: Self.identity(ofExercise: $0)) }
    }

    var mainExercise: Exercise {
        Exercise(name: exerciseName, id: exerciseID ?? Self.identity(ofExercise: exerciseName))
    }

    /// The machine's own record of an exercise, by saved identity or by name.
    public func exercise(id: String?, named name: String) -> Exercise? {
        let nameID = TrainingExerciseIdentity.id(for: name)
        return exercises.first { $0.id == id }
            ?? exercises.first { TrainingExerciseIdentity.id(for: $0.name) == nameID }
    }

    /// The catalog's identity for its own exercises, so sets logged at a machine join the same history.
    private static func identity(ofExercise name: String) -> String {
        let id = TrainingExerciseIdentity.id(for: name)
        return ExerciseCatalog.all.first { TrainingExerciseIdentity.id(for: $0.name) == id }?.id ?? id
    }

    /// Keeps the saved identity for the same exercise. Returns nil when the machine now trains another one.
    public func exerciseID(whenNamed name: String) -> String? {
        TrainingExerciseIdentity.id(for: name) == TrainingExerciseIdentity.id(for: exerciseName)
            ? exerciseID : nil
    }
}

/// One alternative ranked by movement fit, with stable machine identity.
public struct RankedGymMachineAlternative: Codable, Equatable, Identifiable, Sendable {
    public let machine: GymMachineProfile
    /// What to do on the machine: the same exercise when it allows that, otherwise its main one.
    public let exercise: GymMachineProfile.Exercise
    public let fitScore: Int
    public var id: String {
        machine.id
    }
}

public enum GymMachineAlternativeRanker {
    /// Without a movement group, only machines with the same exercise are returned.
    /// Returns every matching option, ordered by exact-exercise fit, then stable display order.
    public static func rank(
        machines: [GymMachineProfile],
        exerciseName: String,
        movementGroup: TrainingCoverageGroup?,
        excluding machineID: String?,
        exerciseID: String? = nil
    ) -> [RankedGymMachineAlternative] {
        machines
            .filter { $0.id != machineID }
            .compactMap { machine in
                let same = machine.exercise(id: exerciseID, named: exerciseName)
                guard same != nil || machine.movementGroup == movementGroup else { return nil }
                return RankedGymMachineAlternative(
                    machine: machine, exercise: same ?? machine.mainExercise, fitScore: same == nil ? 50 : 100
                )
            }
            .sorted {
                if $0.fitScore != $1.fitScore {
                    return $0.fitScore > $1.fitScore
                }
                let firstName = $0.machine.name.folding(
                    options: [.diacriticInsensitive, .caseInsensitive],
                    locale: Locale(identifier: "en_US_POSIX")
                )
                let secondName = $1.machine.name.folding(
                    options: [.diacriticInsensitive, .caseInsensitive],
                    locale: Locale(identifier: "en_US_POSIX")
                )
                if firstName != secondName {
                    return firstName < secondName
                }
                return $0.machine.id < $1.machine.id
            }
    }
}
