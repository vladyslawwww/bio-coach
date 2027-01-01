import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Advice from sets logged in the app")
@MainActor
struct LoggedExerciseAdviceTests {
    private let noon = Date(timeIntervalSince1970: 1_760_000_000)

    private func logged(_ name: String, in gyms: GymSettings = GymSettings()) async throws
        -> TrainingSessionCoordinator
    {
        let coordinator = TrainingSessionCoordinator()
        await coordinator.loadHistory()
        #expect(await coordinator.updateGyms(gyms))
        try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: name, loadKg: 60, reps: 10), on: noon
        )
        return coordinator
    }

    @Test("The next target builds on logged sets, by full or short name", arguments: [
        ("Barbell Back Squat", "squat"), ("squat", "Barbell Back Squat"), ("Sled Drag", " sled drag "),
    ])
    func nextTarget(loggedAs: String, askedAs: String) async throws {
        let history = try await logged(loggedAs).state.history
        let next = TrainingProgressionEngine.recommend(history: history, exerciseName: askedAs)
        #expect(next.basedOnSessionCount == 1)
        #expect(next.action != .calibrate)
        let other = TrainingProgressionEngine.recommend(history: history, exerciseName: "Lat Pulldown")
        #expect(other.action == .calibrate)
    }

    @Test("A set of an exercise the user added keeps the muscle they gave it", arguments: [
        ("Quads", MuscleGroup.quads), ("side delts", .sideDelts), ("upperBack", .upperBack), ("legs", nil),
    ])
    func savedMuscle(text: String, expected: MuscleGroup?) async throws {
        let contraption = TrainingExerciseDefinition(
            id: "garage-contraption",
            name: "Garage contraption",
            primaryMuscle: text,
            secondaryMuscles: [],
            equipment: [],
            cues: [],
            stimulus: .lowerBody,
            loadType: .externalLoad,
            loadEntry: .total,
            loadIncrementKg: 2.5
        )
        let coordinator = try await logged(
            "garage contraption", in: GymSettings(exerciseLibrary: [contraption])
        )
        #expect(coordinator.state.history.first?.sets.first?.muscleGroup == expected)
    }
}
