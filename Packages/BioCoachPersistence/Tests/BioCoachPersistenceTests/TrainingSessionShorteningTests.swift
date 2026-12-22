import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Training session shortening")
@MainActor
struct TrainingSessionShorteningTests {
    private func fixedDate(_ seconds: TimeInterval) -> @Sendable () -> Date {
        { Date(timeIntervalSince1970: seconds) }
    }

    @Test("AC-1: Shortening keeps completed sets and shows fitting unfinished work")
    func shorteningPreservesSetsAndFitsRemainingWork() async throws {
        let repository = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            now: fixedDate(1_760_000_000)
        )
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Bench Press"
        coordinator.logSet()
        let completedSet = try #require(coordinator.state.draft.sets.first)

        coordinator.shortenWorkout(
            remainingMinutes: 10,
            plannedExercises: [
                TrainingExercisePlan(
                    exerciseName: "Bench Press",
                    target: TrainingSetTarget(loadKg: 70, reps: 8, sets: 3)
                ),
                TrainingExercisePlan(
                    exerciseName: "Row",
                    target: TrainingSetTarget(loadKg: 50, reps: 10, sets: 2)
                ),
                TrainingExercisePlan(
                    exerciseName: "Curl",
                    target: TrainingSetTarget(loadKg: 12, reps: 12, sets: 2)
                ),
            ]
        )

        #expect(coordinator.state.draft.sets == [completedSet])
        #expect(coordinator.state.draft.isShortened)
        #expect(coordinator.state.draft.revisedRemainder.map(\.exerciseName) == ["Bench Press", "Row"])
        #expect(coordinator.state.draft.revisedRemainder.map(\.sets) == [2, 1])

        await coordinator.finishWorkout()
        let saved = try #require(await repository.fetchAll().first)
        #expect(saved.sets == [completedSet])
        #expect(saved.isShortened)
    }

    @Test("AC-1: Zero available time shows no remainder and normal completion stays full")
    func zeroTimeAndNormalCompletionAreDistinct() async throws {
        let repository = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            now: fixedDate(1_760_000_000)
        )
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Press"
        coordinator.logSet()
        let completedSet = try #require(coordinator.state.draft.sets.first)

        coordinator.shortenWorkout(
            remainingMinutes: 0,
            plannedExercises: [TrainingExercisePlan(
                exerciseName: "Row",
                target: TrainingSetTarget(loadKg: 50, reps: 10, sets: 2)
            )]
        )
        #expect(coordinator.state.draft.revisedRemainder.isEmpty)
        #expect(coordinator.state.draft.sets == [completedSet])
        await coordinator.finishWorkout()
        let shortenedSessions = try await repository.fetchAll()
        #expect(shortenedSessions.first?.isShortened == true)

        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Squat"
        coordinator.logSet()
        await coordinator.finishWorkout()
        let sessionsAfterNormalFinish = try await repository.fetchAll()
        #expect(sessionsAfterNormalFinish.contains(where: { !$0.isShortened }))
    }
}
