import BioCoachDomain

extension TrainingSessionStore {
    func beginOverride() {
        guard let recommendation else {
            return
        }
        overrideLoadKg = recommendation.target.loadKg ?? loadKg
        overrideReps = recommendation.target.reps
        isOverriding = true
    }

    func applyOverride() {
        guard let recommendation else {
            return
        }
        self.recommendation = recommendation.overridden(
            loadKg: overrideLoadKg,
            reps: overrideReps,
            sets: recommendation.target.sets
        )
        isOverriding = false
        isSuggestionKept = false
    }

    func cancelOverride() {
        isOverriding = false
    }

    func keepSuggestion() {
        isOverriding = false
        isSuggestionKept = true
    }

    func refreshRecommendationFromHistory() {
        guard finishedSession == nil, recommendation == nil, let lastSet = history.last?.sets.last else {
            return
        }
        recommendation = TrainingProgressionEngine.recommend(
            history: history,
            exerciseName: lastSet.exerciseName,
            feedback: feedback
        )
        syncOverrideDefaults()
    }

    func syncOverrideDefaults() {
        overrideLoadKg = recommendation?.target.loadKg ?? loadKg
        overrideReps = recommendation?.target.reps ?? reps
    }
}
