import BioCoachDomain
import Foundation

extension TrainingSessionStore {
    func startRestTimer(duration: TimeInterval) {
        coordinator.startRestTimer(duration: duration)
    }

    func skipRestTimer() {
        coordinator.skipRestTimer()
    }

    func startWorkout(
        isMinimumViableSession: Bool,
        venueID: String? = nil,
        recommendation: TrainingRecommendation? = nil
    ) {
        if coordinator.hasLoadedHistory, !coordinator.state.isLoading {
            coordinator.startWorkout(
                isMinimumViableSession: isMinimumViableSession,
                venueID: venueID,
                recommendation: recommendation
            )
        } else {
            Task {
                await coordinator.startWorkoutWhenReady(
                    isMinimumViableSession: isMinimumViableSession,
                    venueID: venueID,
                    recommendation: recommendation
                )
            }
        }
    }

    func updateDraftVenue(_ venueID: String?) {
        coordinator.updateDraftVenue(venueID)
    }

    func setDraftMembershipEligibility(_ membershipID: String, confirmed: Bool) {
        coordinator.setDraftMembershipEligibility(membershipID, confirmed: confirmed)
    }

    func logSet() {
        coordinator.logSet()
    }

    func editSet(_ set: ExerciseSetLog) {
        coordinator.editSet(set)
    }

    func editHistoricalSet(sessionID: UUID, set: ExerciseSetLog) async -> Bool {
        await coordinator.editHistoricalSet(sessionID: sessionID, set: set)
    }

    func deleteSet(_ set: ExerciseSetLog) {
        coordinator.deleteSet(set)
    }

    func undoDelete() {
        coordinator.undoDelete()
    }

    func finishWorkout() async {
        await coordinator.finishWorkout()
    }

    func shortenWorkout(remainingMinutes: Int, plannedExercises: [TrainingExercisePlan]) {
        coordinator.shortenWorkout(remainingMinutes: remainingMinutes, plannedExercises: plannedExercises)
    }

    func discardWorkout() async {
        await coordinator.discardWorkout()
    }

    func beginOverride() {
        coordinator.beginOverride()
    }

    func selectRecommendation(_ recommendation: TrainingRecommendation) {
        Task { await coordinator.selectRecommendation(recommendation) }
    }

    func applyOverride() async {
        await coordinator.applyOverride()
    }

    func cancelOverride() {
        coordinator.cancelOverride()
    }

    func keepSuggestion() async {
        await coordinator.keepSuggestion()
    }

    func reportConcern(_ concern: TrainingConcern) async {
        await coordinator.reportConcern(concern)
    }

    func resolveConcern(_ decision: TrainingConcernDecision) async {
        await coordinator.resolveConcern(decision)
    }

    func resumePausedPlan() async {
        await coordinator.resumePausedPlan()
    }

    func updateMonthlyFee(_ fee: Double) async {
        await coordinator.updateMonthlyFee(fee)
    }
}
