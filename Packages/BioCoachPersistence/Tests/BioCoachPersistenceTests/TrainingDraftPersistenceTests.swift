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
        first.startRestTimer(duration: 90)

        let reopened = TrainingSessionCoordinator(
            draftRepository: FileTrainingDraftRepository(file: file),
            now: { start.addingTimeInterval(50) }
        )
        await reopened.loadHistory()

        #expect(reopened.state.draft.isActive)
        #expect(reopened.state.draft.exerciseName == "Incline Press")
        #expect(reopened.state.draft.loadKg == 42.5)
        #expect(reopened.state.draft.reps == 11)
        #expect(reopened.state.draft.rir == 1)
        #expect(reopened.state.draft.mindMuscleConnection == 4)
        #expect(reopened.state.draft.perceivedTension == 5)
        #expect(reopened.state.restTimer?.remaining(at: start.addingTimeInterval(50)) == 40)
        #expect(reopened.state.restTimer?.remaining(at: start.addingTimeInterval(91)) == 0)
    }
}
