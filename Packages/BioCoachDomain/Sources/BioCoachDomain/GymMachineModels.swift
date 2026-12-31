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
        self.exerciseID = exerciseID ?? TrainingExerciseIdentity.id(for: exerciseName)
        self.movementGroup = movementGroup
        self.photoData = photoData
        self.settings = settings
        self.loadIncrementKg = loadIncrementKg
        self.cableRatio = cableRatio
    }

    /// Keeps the saved identity for the same exercise. Returns nil when the machine now trains another one.
    public func exerciseID(whenNamed name: String) -> String? {
        TrainingExerciseIdentity.id(for: name) == TrainingExerciseIdentity.id(for: exerciseName)
            ? exerciseID : nil
    }
}

/// Per-venue history of a repeated equipment swap and its reversible learned default.
public struct GymMachineSwapPreference: Codable, Equatable, Identifiable, Sendable {
    public var id: String {
        "\(exerciseID):\(originalMachineID)"
    }

    public let exerciseID: String
    public let originalMachineID: String
    public var replacementMachineID: String
    public var selectionCount: Int
    public var isDefault: Bool

    public init(
        exerciseID: String,
        originalMachineID: String,
        replacementMachineID: String,
        selectionCount: Int = 0,
        isDefault: Bool = false
    ) {
        self.exerciseID = exerciseID
        self.originalMachineID = originalMachineID
        self.replacementMachineID = replacementMachineID
        self.selectionCount = max(0, selectionCount)
        self.isDefault = isDefault
    }
}

/// One alternative ranked by movement fit, with stable machine identity.
public struct RankedGymMachineAlternative: Codable, Equatable, Identifiable, Sendable {
    public let machine: GymMachineProfile
    public let fitScore: Int
    public var id: String {
        machine.id
    }

    public init(machine: GymMachineProfile, fitScore: Int) {
        self.machine = machine
        self.fitScore = fitScore
    }
}

public enum GymMachineAlternativeRanker {
    /// Returns every matching option, ordered by exact-exercise fit, then stable display order.
    public static func rank(
        machines: [GymMachineProfile],
        exerciseName: String,
        movementGroup: TrainingCoverageGroup,
        excluding machineID: String?,
        exerciseID: String? = nil
    ) -> [RankedGymMachineAlternative] {
        machines
            .filter { $0.id != machineID && $0.movementGroup == movementGroup }
            .map { machine in
                let isExactExercise = if let exerciseID {
                    machine.exerciseID == exerciseID
                } else {
                    TrainingExerciseIdentity.id(for: machine.exerciseName)
                        == TrainingExerciseIdentity.id(for: exerciseName)
                }
                let score = isExactExercise ? 100 : 50
                return RankedGymMachineAlternative(machine: machine, fitScore: score)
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
