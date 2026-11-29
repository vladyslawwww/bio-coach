import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Rest timer coordinator")
@MainActor
struct RestTimerCoordinatorTests {
    @Test("AC-1 and AC-3: Start, skip, and restart use the injected clock")
    func restTimerTransitionsUseInjectedClock() {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let coordinator = TrainingSessionCoordinator(now: { now })
        coordinator.startWorkout(isMinimumViableSession: false)

        coordinator.startRestTimer(durationSeconds: 90)
        #expect(coordinator.state.restTimer.deadline == now.addingTimeInterval(90))

        coordinator.restartRestTimer()
        #expect(coordinator.state.restTimer.deadline == now.addingTimeInterval(90))

        coordinator.skipRestTimer()
        #expect(coordinator.state.restTimer.deadline == nil)
    }
}
