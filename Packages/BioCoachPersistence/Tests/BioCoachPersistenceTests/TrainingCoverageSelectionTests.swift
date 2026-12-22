import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Training coverage selection")
@MainActor
struct TrainingCoverageSelectionTests {
    @Test("AC-1: Selecting a balanced exercise preloads its name and target")
    func selectedCoveragePrescriptionStartsTargetedWorkout() async {
        let coordinator = TrainingSessionCoordinator(
            now: { Date(timeIntervalSince1970: 1_760_000_000) }
        )
        let prescription = TrainingCoveragePlanner.plan(
            equipment: .dumbbells,
            availableMinutes: 30,
            history: []
        )[0].recommendation

        await coordinator.selectRecommendation(prescription)
        coordinator.startWorkout(isMinimumViableSession: false)

        #expect(coordinator.state.draft.exerciseName == "Goblet Squat")
        #expect(coordinator.state.draft.reps == 10)
        #expect(coordinator.state.draft.activeTarget == TrainingSetTarget(loadKg: nil, reps: 10, sets: 2))
    }
}
