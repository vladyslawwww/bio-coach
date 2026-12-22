import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Offline starter handoff")
@MainActor
struct TrainingStarterRecommendationTests {
    @Test("AC-1 provider return reviews new evidence without saving until approval")
    func providerReturnReviewsWithoutChangingTheStarter() async throws {
        let sessions = InMemoryWorkoutSessionRepository()
        let plans = InMemoryTrainingPlanRepository()
        let coordinator = coordinator(sessions: sessions, plans: plans, at: 1_760_000_100)
        let starter = starterRecommendation()
        await coordinator.loadHistory()
        coordinator.applyStarterRecommendationIfNeeded(starter)
        let workout = try makeWorkout()
        try await sessions.upsert(workout)

        let review = try #require(await coordinator.reviewStarterWeek(starter))
        #expect(review.recommendation.target == TrainingSetTarget(loadKg: 12, reps: 14, sets: 3))
        #expect(coordinator.state.recommendation == starter)
        #expect(try await plans.load() == nil)

        #expect(try await coordinator.keepStarterWeekReview(review, starter: starter))
        #expect(try await plans.load()?.recommendation == review.recommendation)
        #expect(coordinator.state.isSuggestionKept)
        #expect(try await sessions.fetchAll() == [workout])
    }

    @Test("AC-1 approval rechecks workout changes and respects a training hold")
    func providerReturnRejectsStaleOrHeldReview() async throws {
        let sessions = InMemoryWorkoutSessionRepository()
        let plans = InMemoryTrainingPlanRepository()
        let coordinator = coordinator(sessions: sessions, plans: plans, at: 1_760_000_100)
        let starter = starterRecommendation()
        let workout = try makeWorkout()
        try await sessions.upsert(workout)
        let review = try #require(await coordinator.reviewStarterWeek(starter))
        try await sessions.upsert(WorkoutSession(
            startedAt: workout.startedAt + 60,
            durationMinutes: 20,
            sets: workout.sets
        ))
        #expect(try await !coordinator.keepStarterWeekReview(review, starter: starter))
        #expect(try await plans.load() == nil)

        let paused = TrainingSessionCoordinator(
            repository: sessions,
            planRepository: plans,
            routinePauseIsActive: { _ in true }
        )
        #expect(try await paused.reviewStarterWeek(starter) == nil)
    }

    @Test("AC-1 a finished starter workout keeps its automatic target available for provider review")
    func finishedStarterWorkoutCanBeReviewed() async throws {
        let sessions = InMemoryWorkoutSessionRepository()
        let plans = InMemoryTrainingPlanRepository()
        let coordinator = coordinator(sessions: sessions, plans: plans, at: 1_760_000_100)
        let starter = starterRecommendation()
        await coordinator.loadHistory()
        coordinator.applyStarterRecommendationIfNeeded(starter)
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.loadKg = 12
        coordinator.state.draft.reps = 12
        coordinator.state.draft.rir = 2
        coordinator.logSet()
        await coordinator.finishWorkout()

        let automaticPlan = try #require(try await plans.load())
        #expect(!automaticPlan.isSuggestionKept)
        let review = try #require(await coordinator.reviewStarterWeek(starter))
        #expect(review.recommendation.target == TrainingSetTarget(loadKg: 12, reps: 14, sets: 3))
        #expect(try await plans.load() == automaticPlan)

        #expect(try await coordinator.keepStarterWeekReview(review, starter: starter))
        #expect(try await coordinator.reviewStarterWeek(starter) == nil)
    }

    @Test("Logged evidence replaces the starter fallback and the kept suggestion survives reload")
    func loggedEvidenceDrivesSuggestionAfterStarterWeek() async throws {
        let sessions = InMemoryWorkoutSessionRepository()
        let plans = InMemoryTrainingPlanRepository()
        let workout = try makeWorkout()
        try await sessions.upsert(workout)
        let recommendation = starterRecommendation()

        let firstLaunch = coordinator(sessions: sessions, plans: plans, at: 1_760_000_100)
        await firstLaunch.loadHistory()
        let proposal = firstLaunch.state.recommendation
        #expect(proposal?.action == .addReps)
        #expect(proposal?.target == TrainingSetTarget(loadKg: 12, reps: 14, sets: 3))
        firstLaunch.applyStarterRecommendationIfNeeded(recommendation)
        #expect(firstLaunch.state.recommendation == proposal)
        #expect(firstLaunch.state.history == [workout])

        await firstLaunch.keepSuggestion()
        let reopened = coordinator(sessions: sessions, plans: plans, at: 1_760_000_200)
        await reopened.loadHistory()
        reopened.applyStarterRecommendationIfNeeded(recommendation)
        #expect(reopened.state.recommendation == proposal)
        #expect(reopened.state.isSuggestionKept)
        #expect(reopened.state.history == [workout])
    }

    private func makeWorkout() throws -> WorkoutSession {
        let loggedSet = try ExerciseSetLog(
            exerciseName: "Dumbbell Row",
            loadKg: 12,
            reps: 12,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        return WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 20,
            sets: [loggedSet]
        )
    }

    private func starterRecommendation() -> TrainingRecommendation {
        TrainingRecommendation(
            exerciseName: "Dumbbell Row",
            action: .calibrate,
            target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2),
            explanation: "Starter session based on your saved intake answers.",
            basedOnSessionCount: 0
        )
    }

    private func coordinator(
        sessions: InMemoryWorkoutSessionRepository,
        plans: InMemoryTrainingPlanRepository,
        at seconds: TimeInterval
    ) -> TrainingSessionCoordinator {
        TrainingSessionCoordinator(
            repository: sessions,
            planRepository: plans,
            now: { Date(timeIntervalSince1970: seconds) }
        )
    }
}
