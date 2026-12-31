import Foundation

/// Reusable, editable exercise metadata. `id` remains unchanged when the display name changes.
public struct TrainingExerciseDefinition: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var primaryMuscle: String
    public var secondaryMuscles: [String]
    public var equipment: [String]
    public var cues: [String]
    public var stimulus: TrainingCoverageGroup
    public var category: TrainingExerciseCategory?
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
        verifiedDemoURL: String? = nil,
        category: TrainingExerciseCategory? = nil
    ) {
        self.id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.primaryMuscle = primaryMuscle.trimmingCharacters(in: .whitespacesAndNewlines)
        self.secondaryMuscles = Self.cleaned(secondaryMuscles)
        self.equipment = Self.cleaned(equipment)
        self.cues = Self.cleaned(cues)
        self.stimulus = stimulus
        self.category = category
        self.loadType = loadType
        self.loadEntry = loadEntry
        self.loadIncrementKg = loadIncrementKg
        self.verifiedDemoURL = verifiedDemoURL
    }

    public var exerciseCategory: TrainingExerciseCategory {
        if let category {
            return category
        }
        if loadType == .bodyweight {
            return .bodyweight
        }
        if let match = ExerciseCatalog.match(name: name) {
            return .init(equipment: match.equipment)
        }
        let items = equipment.map(Self.normalized)
        if items.contains(where: { $0.contains("machine") || $0.contains("cable") }) {
            return .machine
        }
        if items.contains(where: { $0.contains("band") }) {
            return .resistanceBand
        }
        return .freeWeight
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
        verifiedDemoURL: String? = nil,
        category: TrainingExerciseCategory? = nil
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
            verifiedDemoURL: resolvedName == self.name ? (verifiedDemoURL ?? self.verifiedDemoURL) : nil,
            category: category ?? self.category
        )
    }

    static func normalized(_ value: String) -> String {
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
