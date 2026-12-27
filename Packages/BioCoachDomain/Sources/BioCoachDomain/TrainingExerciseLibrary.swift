import Foundation

public enum TrainingExerciseLoadType: String, Codable, Equatable, Sendable {
    case bodyweight
    case externalLoad
}

public enum TrainingExerciseLoadEntry: String, Codable, Equatable, Sendable {
    case perSide
    case total
}

/// Reusable, editable exercise metadata. `id` remains unchanged when the display name changes.
public struct TrainingExerciseDefinition: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var primaryMuscle: String
    public var secondaryMuscles: [String]
    public var equipment: [String]
    public var cues: [String]
    public var stimulus: TrainingCoverageGroup
    public var loadType: TrainingExerciseLoadType
    public var loadEntry: TrainingExerciseLoadEntry
    public var loadIncrementKg: Double
    /// Only populated by an independent verifier after matching the demo to this exercise.
    public var verifiedDemoURL: String?

    public init(
        id: String,
        name: String,
        primaryMuscle: String,
        secondaryMuscles: [String],
        equipment: [String],
        cues: [String],
        stimulus: TrainingCoverageGroup,
        loadType: TrainingExerciseLoadType,
        loadEntry: TrainingExerciseLoadEntry,
        loadIncrementKg: Double,
        verifiedDemoURL: String? = nil
    ) {
        self.id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.primaryMuscle = primaryMuscle.trimmingCharacters(in: .whitespacesAndNewlines)
        self.secondaryMuscles = Self.cleaned(secondaryMuscles)
        self.equipment = Self.cleaned(equipment)
        self.cues = Self.cleaned(cues)
        self.stimulus = stimulus
        self.loadType = loadType
        self.loadEntry = loadEntry
        self.loadIncrementKg = loadIncrementKg
        self.verifiedDemoURL = verifiedDemoURL
    }

    public func isSuitable(for stimulus: TrainingCoverageGroup, availableEquipment: [String]) -> Bool {
        guard
            !id.isEmpty,
            !name.isEmpty,
            !primaryMuscle.isEmpty,
            !equipment.isEmpty,
            !cues.isEmpty,
            self.stimulus == stimulus,
            loadIncrementKg.isFinite,
            loadIncrementKg >= 0
        else { return false }
        if loadType == .externalLoad, loadIncrementKg == 0 {
            return false
        }
        let available = Set(availableEquipment.map(Self.normalized))
        return equipment.allSatisfy { available.contains(Self.normalized($0)) }
    }

    public func editing(
        name: String? = nil,
        primaryMuscle: String? = nil,
        secondaryMuscles: [String]? = nil,
        equipment: [String]? = nil,
        cues: [String]? = nil,
        loadType: TrainingExerciseLoadType? = nil,
        loadEntry: TrainingExerciseLoadEntry? = nil,
        loadIncrementKg: Double? = nil,
        verifiedDemoURL: String? = nil
    ) -> Self {
        let resolvedName = name ?? self.name
        return Self(
            id: id,
            name: resolvedName,
            primaryMuscle: primaryMuscle ?? self.primaryMuscle,
            secondaryMuscles: secondaryMuscles ?? self.secondaryMuscles,
            equipment: equipment ?? self.equipment,
            cues: cues ?? self.cues,
            stimulus: stimulus,
            loadType: loadType ?? self.loadType,
            loadEntry: loadEntry ?? self.loadEntry,
            loadIncrementKg: loadIncrementKg ?? self.loadIncrementKg,
            verifiedDemoURL: resolvedName == self.name ? (verifiedDemoURL ?? self.verifiedDemoURL) : nil
        )
    }

    fileprivate static func normalized(_ value: String) -> String {
        value.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        .joined(separator: "-")
    }

    private static func cleaned(_ values: [String]) -> [String] {
        values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

/// Local exercise collection that replaces edited entries and ignores duplicate names.
public struct TrainingExerciseLibrary: Codable, Equatable, Sendable {
    public private(set) var exercises: [TrainingExerciseDefinition]

    public init(exercises: [TrainingExerciseDefinition] = []) {
        self.exercises = []
        for exercise in exercises {
            save(exercise)
        }
    }

    public mutating func save(_ exercise: TrainingExerciseDefinition) {
        guard !exercise.id.isEmpty, !exercise.name.isEmpty else { return }
        let duplicateName = TrainingExerciseDefinition.normalized(exercise.name)
        let conflictsWithOther = exercises.contains {
            $0.id != exercise.id && TrainingExerciseDefinition.normalized($0.name) == duplicateName
        }
        guard !conflictsWithOther else { return }
        if let index = exercises.firstIndex(where: { $0.id == exercise.id }) {
            exercises[index] = exercise
            return
        }
        exercises.append(exercise)
    }
}
