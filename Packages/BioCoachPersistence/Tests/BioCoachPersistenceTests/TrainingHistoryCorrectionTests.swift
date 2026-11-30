import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Offline training history corrections")
@MainActor
struct TrainingHistoryCorrectionTests {
    private func identifier(_ value: String) throws -> UUID {
        try #require(UUID(uuidString: value))
    }

    private func loggedSet(
        id: UUID,
        load: Double,
        reps: Int = 12,
        rir: Int = 1,
        exercise: String = "Incline Press"
    ) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            id: id,
            exerciseName: exercise,
            loadKg: load,
            reps: reps,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    @Test("AC-1: correcting one completed set preserves an active draft and other history")
    func correctionPreservesActiveDraftAndOtherHistory() async throws {
        let sessionID = try identifier("00000000-0000-0000-0000-000000000049")
        let otherID = try identifier("00000000-0000-0000-0000-000000000050")
        let setID = try identifier("00000000-0000-0000-0000-000000000051")
        let otherSetID = try identifier("00000000-0000-0000-0000-000000000052")
        let originalSet = try loggedSet(id: setID, load: 50)
        let untouchedSet = try loggedSet(id: otherSetID, load: 65, exercise: "Row")
        let original = WorkoutSession(
            id: sessionID,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 40,
            sets: [originalSet]
        )
        let untouched = WorkoutSession(
            id: otherID,
            startedAt: Date(timeIntervalSince1970: 1_760_100_000),
            durationMinutes: 35,
            sets: [untouchedSet]
        )
        let repository = InMemoryWorkoutSessionRepository(initial: [original, untouched])
        let coordinator = TrainingSessionCoordinator(repository: repository)
        await coordinator.loadHistory()
        await coordinator.selectRecommendation(TrainingProgressionEngine.recommend(
            history: [original, untouched],
            exerciseName: "Incline Press"
        ))
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Squat"
        coordinator.logSet()
        let activeSets = coordinator.state.draft.sets

        let correction = try loggedSet(id: setID, load: 80)
        #expect(await coordinator.editHistoricalSet(sessionID: sessionID, set: correction))

        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.sets == activeSets)
        #expect(coordinator.state.history.count == 2)
        #expect(coordinator.state.history.first(where: { $0.id == sessionID })?.sets == [correction])
        #expect(coordinator.state.history.first(where: { $0.id == otherID }) == untouched)
        #expect(coordinator.state.refreshNotice?.contains("active workout") == true)

        await coordinator.discardWorkout()
        #expect(coordinator.state.recommendation?.target == TrainingSetTarget(loadKg: 82.5, reps: 8, sets: 3))
    }

    @Test("AC-1: stale saved progression is rejected after a corrected history revision")
    func staleSavedProgressionIsRecalculatedAfterCorrection() async throws {
        let sessionID = try identifier("00000000-0000-0000-0000-000000000053")
        let setID = try identifier("00000000-0000-0000-0000-000000000054")
        let correction = try loggedSet(id: setID, load: 80)
        let session = WorkoutSession(
            id: sessionID,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 40,
            sets: [correction]
        )
        let stale = TrainingRecommendation(
            exerciseName: "Incline Press",
            action: .progressLoad,
            target: TrainingSetTarget(loadKg: 12.5, reps: 8, sets: 3),
            explanation: "Previously stored target.",
            basedOnSessionCount: 1,
            isOverridden: true
        )
        let repository = InMemoryWorkoutSessionRepository(initial: [session])
        let planRepository = InMemoryTrainingPlanRepository(initial: TrainingPlanSnapshot(
            lastSessionID: sessionID,
            historyRevision: "older-history",
            feedback: .neutral,
            recommendation: stale,
            isSuggestionKept: true
        ))
        let coordinator = TrainingSessionCoordinator(repository: repository, planRepository: planRepository)
        await coordinator.loadHistory()

        #expect(coordinator.state.recommendation?.isOverridden == false)
        #expect(coordinator.state.recommendation?.target == TrainingSetTarget(loadKg: 82.5, reps: 8, sets: 3))
        #expect(!coordinator.state.isSuggestionKept)
    }
}
