import BioCoachDomain
import Foundation
import Testing

@Suite("Training exercise library AC-1")
struct TrainingExerciseLibraryTests {
    @Test("AC-1 accepts a complete exercise that matches stimulus and available equipment")
    func acceptsMatchingExercise() {
        let exercise = TrainingExerciseDefinition(
            id: "custom-row-1",
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: ["Biceps", "Rear delts"],
            equipment: ["Resistance band"],
            cues: ["Brace your trunk", "Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1.25
        )

        #expect(exercise.isSuitable(for: .pull, availableEquipment: ["Resistance band"]))
        #expect(exercise.secondaryMuscles == ["Biceps", "Rear delts"])
        #expect(exercise.loadIncrementKg == 1.25)
    }

    @Test("AC-1 rejects an exercise that cannot meet the requested stimulus or equipment")
    func rejectsMismatchedExercise() {
        let exercise = TrainingExerciseDefinition(
            id: "custom-row-1",
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1
        )

        #expect(!exercise.isSuitable(for: .push, availableEquipment: ["Resistance band"]))
        #expect(!exercise.isSuitable(for: .pull, availableEquipment: ["Bodyweight"]))
    }

    @Test("AC-1 edits keep the stable exercise identity and duplicate names resolve to one entry")
    func editsAndDuplicatesKeepIdentity() {
        let original = TrainingExerciseDefinition(
            id: "custom-row-1",
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1
        )
        let edited = original.editing(name: "One arm band row", primaryMuscle: "Lats")
        var library = TrainingExerciseLibrary(exercises: [original])

        library.save(edited)
        library.save(TrainingExerciseDefinition(
            id: "another-id",
            name: "ONE ARM BAND ROW",
            primaryMuscle: "Lats",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1
        ))

        #expect(edited.id == original.id)
        #expect(library.exercises.count == 1)
        #expect(library.exercises[0].id == original.id)
        #expect(library.exercises[0].name == "One arm band row")
    }

    @Test("AC-1 editing an exercise cannot rename it onto another exercise's name")
    func editingCannotCreateDuplicateName() {
        let first = TrainingExerciseDefinition(
            id: "custom-row-1",
            name: "One arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1
        )
        let second = TrainingExerciseDefinition(
            id: "custom-row-2",
            name: "Seated cable row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Cable"],
            cues: ["Keep chest tall"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .total,
            loadIncrementKg: 2.5
        )
        var library = TrainingExerciseLibrary(exercises: [first, second])

        library.save(second.editing(name: "one arm band row"))

        #expect(library.exercises.count == 2)
        #expect(library.exercises.first(where: { $0.id == second.id })?.name == "Seated cable row")
    }

    @Test("AC-1 renaming a saved exercise leaves its logged history available by stable ID")
    func renamedExerciseRetainsHistory() throws {
        let exercise = TrainingExerciseDefinition(
            id: "custom-row-1",
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: ["Biceps"],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1.25
        )
        let loggedSet = try ExerciseSetLog(
            exerciseName: exercise.name,
            exerciseID: exercise.id,
            loadKg: 12.5,
            reps: 12,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let history = [WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 30,
            sets: [loggedSet],
            isGymVisit: false
        )]
        let edited = exercise.editing(name: "One arm band row")
        let recommendation = TrainingProgressionEngine.recommend(
            history: history,
            exerciseName: edited.name,
            exerciseID: edited.id
        )

        #expect(edited.id == exercise.id)
        #expect(edited.verifiedDemoURL == nil)
        #expect(recommendation.basedOnSessionCount == 1)
        #expect(recommendation.target.loadKg == 12.5)
    }

    @Test func editingCuesWithoutRenamingPreservesVerifiedDemoURL() {
        let demoURL = "https://example.com/row-demo"
        let exercise = TrainingExerciseDefinition(
            id: "custom-row-demo",
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1,
            verifiedDemoURL: demoURL
        )
        let editedCues = exercise.editing(cues: ["Pause at ribcage"])
        let renamed = exercise.editing(name: "One arm band row")

        #expect(editedCues.verifiedDemoURL == demoURL)
        #expect(renamed.verifiedDemoURL == nil)
    }
}
