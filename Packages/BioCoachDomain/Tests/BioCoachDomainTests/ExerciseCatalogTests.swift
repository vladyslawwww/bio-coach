import BioCoachDomain
import BioCoachTestSupport
import Foundation
import Testing

@Suite("Exercise catalog, legacy decoding, and volume landmark properties")
struct ExerciseCatalogTests {
    @Test("FAC-4: Curated catalog covers 50+ movements across all 14 muscle groups")
    func catalogCoverageAndSubstitutions() {
        #expect(ExerciseCatalog.all.count >= 50)
        for muscle in MuscleGroup.allCases {
            #expect(!ExerciseCatalog.exercises(for: muscle).isEmpty)
        }
        let swaps = ExerciseCatalog.substitutions(for: "Back Squat", maxJointStress: .low)
        #expect(!swaps.isEmpty)
        #expect(swaps.allSatisfy { $0.primaryMuscle == .quads && $0.jointStress == .low })
        #expect(!swaps.contains { $0.name == "Back Squat" })

        let allQuadSwaps = ExerciseCatalog.substitutions(for: "Back Squat")
        #expect(allQuadSwaps.first?.jointStress == .low)
        #expect(allQuadSwaps.last?.jointStress == .moderate)

        let chestSwaps = ExerciseCatalog.substitutions(for: "Incline Dumbbell Press")
        #expect(chestSwaps.first?.jointStress == .low)
        #expect(chestSwaps.last?.jointStress == .high)

        let dbSwaps = ExerciseCatalog.substitutions(
            for: "Flat Barbell Bench Press",
            preferredEquipment: .dumbbell
        )
        #expect(dbSwaps.first?.equipment == .dumbbell)
        #expect(ExerciseCatalog.match(name: "   ") == nil)
        #expect(ExerciseCatalog.match(name: "Bench Press")?.id == "flat_bb_bench")
        #expect(ExerciseCatalog.match(name: "Squat")?.id == "back_squat")
        #expect(ExerciseCatalog.match(name: "Pull-up")?.id == "pull_up")
        #expect(ExerciseCatalog.search(query: "hack", muscle: .quads, equipment: .machine).count == 1)
        #expect(ExerciseCatalog.search(query: "hack", muscle: .quads, equipment: .dumbbell).isEmpty)
        #expect(ExerciseCatalog.search(query: "hack", muscle: .chest, equipment: .machine).isEmpty)
    }

    @Test("FAC-1 & FAC-4: Renaming a planned lift resolves the new muscle and updates the active slot")
    func draftRenameAndSlotSubstitution() throws {
        let plan = MesocycleEngine.buildPlan(
            template: .upperLower4x,
            createdAt: Date(timeIntervalSince1970: 1_760_000_000)
        )
        var draft = TrainingDraftState()
        draft.start(plannedDay: plan.days[0], isMinimumViableSession: false)
        #expect(draft.muscleGroup == .chest)

        // Renaming to Back Squat must never keep stale .chest muscleGroup.
        draft.exerciseName = "Back Squat"
        try draft.logSet(newID: UUID())
        #expect(draft.sets.first?.muscleGroup == .quads)

        // Substituting via catalog updates the planned day slot in place.
        let swap = try #require(ExerciseCatalog.find(id: "machine_chest_press"))
        draft.selectCatalogExercise(swap)
        #expect(draft.plannedDay?.slots.first?.exerciseName == "Machine Chest Press")

        // Editing a previously logged set must not overwrite a different active planned slot.
        let loggedSet = try #require(draft.sets.first)
        draft.applyPlannedSlot(plan.days[0].slots[1])
        draft.beginEditing(loggedSet)
        let legPress = try #require(ExerciseCatalog.find(id: "leg_press"))
        draft.selectCatalogExercise(legPress)
        #expect(draft.exerciseName == "45-Degree Leg Press")
        #expect(draft.plannedDay?.slots[1].exerciseName == plan.days[0].slots[1].exerciseName)
    }

    @Test("FAC-5: Legacy TrainingDraftState JSON decodes without technique or plannedDay")
    func legacyDraftDecodingCompatibility() throws {
        let legacyDraftJSON = """
        {
          "isActive": true,
          "isMinimumViableSession": false,
          "sets": [],
          "exerciseName": "Back Squat",
          "loadKg": 80.0,
          "reps": 8,
          "rir": 2,
          "mindMuscleConnection": 4,
          "perceivedTension": 4
        }
        """
        let decoded = try JSONDecoder().decode(TrainingDraftState.self, from: Data(legacyDraftJSON.utf8))
        #expect(decoded.technique == .straight)
        #expect(decoded.isGymVisit)
        #expect(decoded.plannedDay == nil)
    }

    @Test("FAC-5: ExerciseSetLog decodes legacy JSON without technique or muscleGroup")
    func legacySetLogDecodingCompatibility() throws {
        let legacyJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "exerciseName": "Back Squat",
          "loadKg": 100.0,
          "reps": 8,
          "rir": 2,
          "mindMuscleConnection": 4,
          "perceivedTension": 5
        }
        """
        let decoded = try JSONDecoder().decode(ExerciseSetLog.self, from: Data(legacyJSON.utf8))
        #expect(decoded.technique == .straight)
        #expect(decoded.muscleGroup == nil)
        #expect(decoded.loadKg == 100.0)
    }

    @Test("Property: VolumeLandmarks always enforce monotonic MV <= MEV <= MAV <= MRV")
    func volumeLandmarksMonotonicProperty() {
        var rng = SeededGenerator(seed: 0xB10C_0AC4)
        for _ in 0 ..< 100 {
            let landmarks = VolumeLandmarks(
                mv: Int.random(in: -5 ... 30, using: &rng),
                mev: Int.random(in: -5 ... 30, using: &rng),
                mavLow: Int.random(in: -5 ... 30, using: &rng),
                mavHigh: Int.random(in: -5 ... 30, using: &rng),
                mrv: Int.random(in: -5 ... 30, using: &rng)
            )
            #expect(landmarks.mv >= 0)
            #expect(landmarks.mv <= landmarks.mev)
            #expect(landmarks.mev <= landmarks.mavLow)
            #expect(landmarks.mavLow <= landmarks.mavHigh)
            #expect(landmarks.mavHigh <= landmarks.mrv)
        }
    }

    @Test func revisingHistoricalSetKeepsTechniqueAndCustomMuscle() throws {
        let original = try ExerciseSetLog(
            exerciseName: "Custom row variation",
            loadKg: 30,
            reps: 12,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 3,
            technique: .dropSet,
            muscleGroup: .upperBack
        )
        let edited = try original.revising(
            exerciseName: original.exerciseName,
            loadKg: 32,
            reps: 11,
            rir: 1,
            ratings: (4, 3)
        )
        #expect(edited.id == original.id)
        #expect(edited.loadKg == 32)
        #expect(edited.technique == .dropSet)
        #expect(edited.muscleGroup == .upperBack)
    }
}
