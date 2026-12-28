import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Active training draft persistence")
@MainActor
struct TrainingDraftPersistenceTests {
    @Test("AC-1 restores working values and rest deadline from a reopened store")
    func restoresDraftAndDeadline() async {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-training-draft-\(UUID().uuidString).json")
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let first = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file),
            now: { start }
        )
        first.startWorkout(isMinimumViableSession: false)
        first.state.draft.exerciseName = "Incline Press"
        first.state.draft.loadKg = 42.5
        first.state.draft.reps = 11
        first.state.draft.rir = 1
        first.state.draft.mindMuscleConnection = 4
        first.state.draft.perceivedTension = 5
        first.logSet()
        first.startRestTimer(duration: 90)

        let reopenedBeforeExpiry = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file),
            now: { start.addingTimeInterval(50) }
        )
        await reopenedBeforeExpiry.loadHistory()

        #expect(reopenedBeforeExpiry.state.draft.isActive)
        #expect(reopenedBeforeExpiry.state.draft.exerciseName == "Incline Press")
        #expect(reopenedBeforeExpiry.state.draft.sets.count == 1)
        let restoredSet = reopenedBeforeExpiry.state.draft.sets.first
        #expect(restoredSet?.loadKg == 42.5)
        #expect(restoredSet?.reps == 11)
        #expect(restoredSet?.rir == 1)
        #expect(restoredSet?.mindMuscleConnection == 4)
        #expect(restoredSet?.perceivedTension == 5)
        #expect(reopenedBeforeExpiry.state.restTimer?.remaining(at: start.addingTimeInterval(50)) == 40)

        let reopenedAfterExpiry = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file),
            now: { start.addingTimeInterval(91) }
        )
        await reopenedAfterExpiry.loadHistory()

        #expect(reopenedAfterExpiry.state.draft.isActive)
        #expect(reopenedAfterExpiry.state.draft.sets.count == 1)
        #expect(reopenedAfterExpiry.state.restTimer?.remaining(at: start.addingTimeInterval(91)) == 0)
    }

    @Test("AC-1: shortened remainder and completed working sets survive reopening")
    func restoresShortenedOutcomeAndWorkingSets() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-shortened-training-\(UUID().uuidString).json")
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let draftRepository = FileTrainingDraftRepository(file: file)
        let first = TrainingSessionCoordinator(draftRepository: draftRepository, now: { start })
        first.startWorkout(isMinimumViableSession: false)
        first.state.draft.exerciseName = "Bench Press"
        first.logSet()
        let completedSet = try #require(first.state.draft.sets.first)
        first.shortenWorkout(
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

        let reopened = TrainingSessionCoordinator(draftRepository: draftRepository, now: { start })
        await reopened.loadHistory()

        #expect(reopened.state.draft.sets == [completedSet])
        #expect(reopened.state.draft.isShortened)
        #expect(reopened.state.draft.remainingTimeMinutes == 10)
        #expect(reopened.state.draft.revisedRemainder.map(\.exerciseName) == ["Bench Press", "Row"])
        #expect(reopened.state.draft.revisedRemainder.map(\.sets) == [2, 1])
    }

    @Test("FAC-2: a restored planned workout still commits against its original block day")
    func restoredPlannedContextReachesCompletion() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-planned-training-\(UUID().uuidString).json")
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let plan = MesocycleEngine.buildPlan(template: .upperLower4x, createdAt: start)
        let day = try #require(plan.nextDay)
        let context = PlannedMesocycleSession(plan: plan, day: day)
        let first = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file), now: { start }
        )
        first.startPlannedWorkout(day: day, context: context, isMinimumViableSession: false)
        first.logSet()

        let reopened = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file), now: { start }
        )
        await reopened.loadHistory()
        #expect(reopened.state.draft.plannedSession == context)
        await reopened.finishWorkout()

        let finishedContext = try #require(reopened.state.finishedPlannedSession)
        #expect(reopened.state.finishedSession?.sets.count == 1)
        #expect(!reopened.state.draft.isActive)
        #expect(finishedContext.matches(plan))
        #expect(!finishedContext.matches(MesocycleEngine.advanceDay(in: plan)))
    }
}
