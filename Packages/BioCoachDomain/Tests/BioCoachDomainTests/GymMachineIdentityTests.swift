import BioCoachDomain
import Foundation
import Testing

@Suite("Gym machine identity and history")
struct GymMachineIdentityTests {
    @Test("Progression keeps loads separate for two machines and restores the selected machine")
    func progressionIsScopedToVenueAndMachine() throws {
        let first = try ExerciseSetLog(
            exerciseName: "Chest Press",
            exerciseID: "chest-press",
            machineID: "machine-a",
            venueID: "gym-a",
            loadKg: 40,
            reps: 12,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let second = try ExerciseSetLog(
            exerciseName: "Chest Press",
            exerciseID: "chest-press",
            machineID: "machine-b",
            venueID: "gym-a",
            loadKg: 70,
            reps: 12,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let firstSession = WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 30,
            sets: [first],
            venueID: "gym-a"
        )
        let secondSession = WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_100_000),
            durationMinutes: 30,
            sets: [second],
            venueID: "gym-a"
        )
        let history = [firstSession, secondSession]

        let firstMachineTarget = TrainingProgressionEngine.recommend(
            history: history, exerciseName: "Chest Press", venueID: "gym-a", machineID: "machine-a"
        )
        let secondMachineTarget = TrainingProgressionEngine.recommend(
            history: history, exerciseName: "Chest Press", venueID: "gym-a", machineID: "machine-b"
        )

        #expect(firstMachineTarget.target.loadKg == 42.5)
        #expect(firstMachineTarget.target.reps == 8)
        #expect(secondMachineTarget.target.loadKg == 72.5)
        #expect(secondMachineTarget.target.reps == 8)
    }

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

    @Test("Older saved sets decode without equipment identities")
    func legacySetRemainsReadable() throws {
        let legacyJSON = #"""
        {
          "id": "00000000-0000-0000-0000-000000000001",
          "exerciseName": "Back Squat",
          "loadKg": 80,
          "reps": 8,
          "rir": 2,
          "mindMuscleConnection": 3,
          "perceivedTension": 4
        }
        """#
        let set = try JSONDecoder().decode(ExerciseSetLog.self, from: Data(legacyJSON.utf8))

        #expect(set.exerciseName == "Back Squat")
        #expect(set.exerciseID == nil)
        #expect(set.machineID == nil)
        #expect(set.venueID == nil)
    }

    @Test("Progression keeps loads separate across different venues")
    func progressionIsScopedToVenue() throws {
        let homeSet = try ExerciseSetLog(
            exerciseName: "Lat Pulldown",
            exerciseID: "lat-pulldown",
            venueID: "home-gym",
            loadKg: 45,
            reps: 10,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let commercialSet = try ExerciseSetLog(
            exerciseName: "Lat Pulldown",
            exerciseID: "lat-pulldown",
            venueID: "commercial-gym",
            loadKg: 80,
            reps: 12,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let history = [
            WorkoutSession(
                startedAt: Date(timeIntervalSince1970: 1_760_000_000),
                durationMinutes: 30,
                sets: [homeSet],
                venueID: "home-gym"
            ),
            WorkoutSession(
                startedAt: Date(timeIntervalSince1970: 1_760_100_000),
                durationMinutes: 30,
                sets: [commercialSet],
                venueID: "commercial-gym"
            ),
        ]
        let recommendation = TrainingProgressionEngine.recommend(
            history: history,
            exerciseName: "Lat Pulldown",
            venueID: "home-gym"
        )
        #expect(recommendation.target.loadKg == 45)
        #expect(recommendation.action == .addReps)
    }
}
