import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private func savedTrainingConcernFixture() throws -> (WorkoutSession, TrainingPlanSnapshot) {
    let sessionID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000077"))
    let set = try ExerciseSetLog(
        exerciseName: "Back Squat",
        loadKg: 100,
        reps: 10,
        rir: 2,
        mindMuscleConnection: 4,
        perceivedTension: 4
    )
    let session = WorkoutSession(
        id: sessionID,
        startedAt: Date(timeIntervalSince1970: 1_760_000_000),
        durationMinutes: 45,
        sets: [set]
    )
    let plan = TrainingPlanSnapshot(
        lastSessionID: sessionID,
        feedback: .neutral,
        recommendation: TrainingRecommendation(
            exerciseName: "Back Squat",
            action: .holdLoad,
            target: TrainingSetTarget(loadKg: 100, reps: 10, sets: 4),
            explanation: "Saved target.",
            basedOnSessionCount: 1
        )
    )
    return (session, plan)
}

@Suite("Training concern plan safety")
@MainActor
struct TrainingConcernCoordinatorTests {
    @Test("AC-1: A reported concern keeps the saved plan and holds progression until a choice")
    func reportedConcernPreservesPlanAndHoldsProgression() async throws {
        let (session, plan) = try savedTrainingConcernFixture()
        let sessions = InMemoryWorkoutSessionRepository(initial: [session])
        let plans = InMemoryTrainingPlanRepository(initial: plan)
        let coordinator = TrainingSessionCoordinator(
            repository: sessions,
            planRepository: plans,
            now: { Date(timeIntervalSince1970: 1_760_050_000) }
        )
        await coordinator.loadHistory()
        let savedRecommendation = try #require(coordinator.state.recommendation)

        await coordinator.reportConcern(.pain)
        let correctedSet = try ExerciseSetLog(
            id: #require(session.sets.first?.id),
            exerciseName: "Back Squat",
            loadKg: 100,
            reps: 12,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let corrected = await coordinator.editHistoricalSet(sessionID: session.id, set: correctedSet)
        #expect(corrected)
        #expect(coordinator.state.history.first?.sets.first?.reps == 12)
        await coordinator.selectRecommendation(TrainingRecommendation(
            exerciseName: "Back Squat",
            action: .progressLoad,
            target: TrainingSetTarget(loadKg: 105, reps: 8, sets: 4),
            explanation: "Progress from history.",
            basedOnSessionCount: 2
        ))
        coordinator.startWorkout(isMinimumViableSession: false)

        #expect(coordinator.state.pendingConcern == .pain)
        #expect(coordinator.state.recommendation == savedRecommendation)
        #expect(!coordinator.state.draft.isActive)
        let persistedPlan = try #require(await plans.load())
        #expect(persistedPlan.pendingConcern == .pain)
        #expect(persistedPlan.recommendation == savedRecommendation)

        let reopened = TrainingSessionCoordinator(repository: sessions, planRepository: plans)
        await reopened.loadHistory()
        #expect(reopened.state.pendingConcern == .pain)
        #expect(reopened.state.recommendation == savedRecommendation)
    }

    @Test("AC-1: A confirmed skip only holds the plan for the report day")
    func confirmedSkipExpiresOnFollowingDay() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_760_050_000)
        let (session, plan) = try savedTrainingConcernFixture()
        let sessions = InMemoryWorkoutSessionRepository(initial: [session])
        let plans = InMemoryTrainingPlanRepository(initial: plan)
        let coordinator = TrainingSessionCoordinator(
            repository: sessions,
            planRepository: plans,
            now: { fixedNow }
        )
        await coordinator.loadHistory()
        await coordinator.reportConcern(.illness)
        await coordinator.resolveConcern(.skip)

        let today = TrainingSessionCoordinator(repository: sessions, planRepository: plans, now: { fixedNow })
        await today.loadHistory()
        #expect(today.state.concernDecision == .skip)
        #expect(today.state.recommendation == nil)

        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: fixedNow)
            ?? fixedNow.addingTimeInterval(100_000)
        let tomorrow = TrainingSessionCoordinator(
            repository: sessions,
            planRepository: plans,
            now: { nextDay }
        )
        await tomorrow.loadHistory()
        #expect(tomorrow.state.concernDecision == nil)
        #expect(tomorrow.state.recommendation != nil)
    }
}
