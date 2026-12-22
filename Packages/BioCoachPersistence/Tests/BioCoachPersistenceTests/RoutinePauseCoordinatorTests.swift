import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private actor RoutinePauseTestFlag {
    private var active: Bool

    init(active: Bool) {
        self.active = active
    }

    func isActive() -> Bool {
        active
    }

    func resume() {
        active = false
    }
}

@Suite("Routine pause and training progression")
@MainActor
struct RoutinePauseCoordinatorTests {
    @Test("AC-1: An active routine pause keeps the workout log and suppresses automatic replanning")
    func pauseRetainsSessionWithoutReplanning() async {
        let pause = RoutinePauseTestFlag(active: true)
        let coordinator = TrainingSessionCoordinator(
            routinePauseIsActive: { _ in await pause.isActive() },
            now: { Date(timeIntervalSince1970: 1_760_000_000) }
        )
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Incline Press"
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 12
        coordinator.state.draft.rir = 1
        coordinator.logSet()

        await coordinator.finishWorkout()

        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.recommendation == nil)

        await pause.resume()
        #expect(await pause.isActive() == false)
        await coordinator.refreshRecommendationForCurrentEvidence()
        #expect(coordinator.state.history.last?.sets.last?.exerciseName == "Incline Press")
        #expect(coordinator.state.recommendation != nil)
    }
}
