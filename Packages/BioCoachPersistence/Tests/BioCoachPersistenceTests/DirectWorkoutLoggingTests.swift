import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Direct FitNotes set logging persistence")
@MainActor
struct DirectWorkoutLoggingTests {
    private let dayOne = Date(timeIntervalSince1970: 1_765_000_000)

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test("Appends sets to the same day session, updates sets, and removes empty sessions on delete")
    func directLogUpdateAndDeleteRoundTrip() async throws {
        let repo = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(repository: repo, now: { dayOne })
        await coordinator.loadHistory()

        let first = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 80, reps: 8, rir: 2, note: "Smooth"),
            on: dayOne,
            calendar: utc
        )
        let second = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 82.5, reps: 6, rir: 1),
            on: dayOne.addingTimeInterval(120),
            calendar: utc
        )
        #expect(first.session.id == second.session.id)
        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.history[0].sets.count == 2)

        _ = try await coordinator.updateDirectSet(
            sessionID: first.session.id,
            setID: first.set.id,
            input: DirectSetInput(
                exerciseName: "Bench Press",
                loadKg: 85,
                reps: 8,
                rir: 1,
                note: "Felt strong"
            )
        )
        #expect(coordinator.state.history[0].sets[0].loadKg == 85)
        #expect(coordinator.state.history[0].sets[0].note == "Felt strong")

        try await coordinator.deleteDirectSet(sessionID: first.session.id, setID: first.set.id)
        #expect(coordinator.state.history[0].sets.count == 1)

        try await coordinator.deleteDirectSet(sessionID: first.session.id, setID: second.set.id)
        #expect(coordinator.state.history.isEmpty)
        #expect(try await repo.fetchAll().isEmpty)
    }
}
