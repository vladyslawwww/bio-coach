import SpindleDomain
import Testing

@Suite("Exercises the user added")
struct TrainingExerciseLibraryTests {
    private func row(_ id: String, name: String) -> TrainingExerciseDefinition {
        TrainingExerciseDefinition(
            id: id,
            name: name,
            primaryMuscle: "Back",
            secondaryMuscles: [" Biceps ", " "],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1
        )
    }

    @Test("Saving the same exercise again replaces it in place")
    func savingReplaces() {
        var library = TrainingExerciseLibrary(exercises: [
            row("one", name: "Band row"), row("two", name: "Cable row"),
        ])
        library.save(row("one", name: "One arm band row"))
        #expect(library.exercises.map(\.id) == ["one", "two"])
        #expect(library.exercises.map(\.name) == ["One arm band row", "Cable row"])
    }

    @Test("Another exercise cannot take a name that is in use, whatever its spelling")
    func duplicateNames() {
        var library = TrainingExerciseLibrary(exercises: [
            row("one", name: "Band row"), row("two", name: "Cable row"),
        ])
        library.save(row("three", name: "BAND-ROW"))
        library.save(row("two", name: "bänd row"))
        #expect(library.exercises.map(\.name) == ["Band row", "Cable row"])
    }

    @Test("An exercise needs an ID and a name, and blank details are dropped")
    func blankDetails() {
        let library = TrainingExerciseLibrary(exercises: [
            row(" ", name: "Band row"), row("two", name: "  "), row("three", name: " Cable row "),
        ])
        #expect(library.exercises.map(\.name) == ["Cable row"])
        #expect(library.exercises.first?.secondaryMuscles == ["Biceps"])
    }

    @Test("Without a category, the load type decides first and the equipment after it", arguments: [
        (TrainingExerciseLoadType.bodyweight, TrainingExerciseCategory.bodyweight),
        (.externalLoad, .resistanceBand),
    ])
    func category(loadType: TrainingExerciseLoadType, expected: TrainingExerciseCategory) {
        let exercise = TrainingExerciseDefinition(
            id: "new",
            name: "Something new",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: [],
            stimulus: .pull,
            loadType: loadType,
            loadEntry: .perSide,
            loadIncrementKg: 1
        )
        #expect(exercise.exerciseCategory == expected)
    }
}
