import Foundation
import SpindleDomain
import Testing

@Suite("Gym machine identity and history")
struct GymMachineIdentityTests {
    @Test("Alternative ranking returns every suitable machine and puts exact exercise matches first")
    func alternativesAreRankedWithoutFixedCap() {
        let machines = (0 ..< 8).map { index in
            GymMachineProfile(
                id: "machine-\(index)",
                name: "Machine \(index)",
                exerciseName: index == 7 ? "Chest Press" : "Incline Press",
                movementGroup: .push
            )
        }
        let ranked = GymMachineAlternativeRanker.rank(
            machines: machines,
            exerciseName: "Chest Press",
            movementGroup: .push,
            excluding: "machine-0"
        )

        #expect(ranked.count == 7)
        #expect(ranked.first?.machine.id == "machine-7")
        #expect(ranked.contains(where: { $0.machine.id == "machine-6" }))
    }

    @Test("A saved exercise identity ranks its own machine first despite a different display name")
    func savedExerciseIdentityRanksFirst() {
        let machines = [("a-other", "row"), ("z-match", "press-custom")].map { id, exerciseID in
            GymMachineProfile(
                id: id, name: id, exerciseName: "Plate Press", exerciseID: exerciseID, movementGroup: .push
            )
        }
        let ranked = GymMachineAlternativeRanker.rank(
            machines: machines,
            exerciseName: "Renamed Press",
            movementGroup: .push,
            excluding: nil,
            exerciseID: "press-custom"
        )
        #expect(ranked.map(\.machine.id) == ["z-match", "a-other"])
        #expect(ranked.map(\.fitScore) == [100, 50])
    }

    @Test("Equal machine names use stable machine identity as the tie-breaker")
    func equalMachineNamesUseStableIdentityOrder() {
        let machines = [
            GymMachineProfile(
                id: "machine-z",
                name: "Cable Stack",
                exerciseName: "Incline Press",
                movementGroup: .push
            ),
            GymMachineProfile(
                id: "machine-a",
                name: "cable stack",
                exerciseName: "Incline Press",
                movementGroup: .push
            ),
        ]

        let ranked = GymMachineAlternativeRanker.rank(
            machines: machines,
            exerciseName: "Chest Press",
            movementGroup: .push,
            excluding: nil
        )

        #expect(ranked.map(\.machine.id) == ["machine-a", "machine-z"])
    }

    @Test("Machine rename and photo replacement preserve its stable identity")
    func editedMachineKeepsIdentity() {
        let original = GymMachineProfile(
            id: "press-1",
            name: "Press A",
            exerciseName: "Chest Press",
            movementGroup: .push,
            photoData: Data([1, 2, 3])
        )
        let edited = GymMachineProfile(
            id: original.id,
            name: "Press B",
            description: "Seat 4",
            exerciseName: "Plate-loaded press",
            exerciseID: original.exerciseID,
            movementGroup: .push,
            photoData: Data([4, 5, 6])
        )
        #expect(edited.id == original.id)
        #expect(edited.exerciseID == original.exerciseID)
        #expect(edited.name == "Press B")
        #expect(edited.exerciseName == "Plate-loaded press")
        #expect(edited.photoData == Data([4, 5, 6]))
        #expect(TrainingExerciseIdentity.id(for: "Chest Press") == "chest-press")
    }
}
