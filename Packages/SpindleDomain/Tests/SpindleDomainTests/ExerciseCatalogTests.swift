import Foundation
import SpindleDomain
import SpindleTestSupport
import Testing

@Suite("Exercise catalog and volume landmark properties")
struct ExerciseCatalogTests {
    @Test("FAC-4: Curated catalog covers 50+ movements across all 14 muscle groups")
    func catalogCoverageAndSubstitutions() {
        #expect(ExerciseCatalog.all.count >= 50)
        for muscle in MuscleGroup.allCases {
            #expect(ExerciseCatalog.all.contains { $0.primaryMuscle == muscle })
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
        #expect(ExerciseCatalog.search(query: "hack", muscle: .quads) { $0.equipment == .machine }.count == 1)
        #expect(ExerciseCatalog.search(query: "hack", muscle: .quads) { $0.equipment == .dumbbell }.isEmpty)
        #expect(ExerciseCatalog.search(query: "hack", muscle: .chest) { $0.equipment == .machine }.isEmpty)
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
