import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private enum TestRepositoryFailure: Error, Equatable {
    case upsertFailed
    case fetchFailed
}

private actor ControlledWorkoutSessionRepository: WorkoutSessionRepositoryProtocol {
    private var storage: [UUID: WorkoutSession] = [:]
    private var upsertContinuation: CheckedContinuation<Void, any Error>?
    private var upsertWaiter: CheckedContinuation<Void, Never>?
    private var hasEnteredUpsert = false
    private var shouldSuspendUpsert = false
    private var upsertError: (any Error)?
    private var fetchError: (any Error)?
    private(set) var upsertCount = 0

    func configure(
        suspendUpsert: Bool = false,
        upsertError: (any Error)? = nil,
        fetchError: (any Error)? = nil
    ) {
        shouldSuspendUpsert = suspendUpsert
        self.upsertError = upsertError
        self.fetchError = fetchError
    }

    func waitUntilUpsertStarts() async {
        if hasEnteredUpsert {
            return
        }
        await withCheckedContinuation { continuation in
            upsertWaiter = continuation
        }
    }

    func resumeUpsert() {
        let continuation = upsertContinuation
        upsertContinuation = nil
        continuation?.resume()
    }

    func upsert(_ session: WorkoutSession) async throws {
        upsertCount += 1
        hasEnteredUpsert = true
        let waiter = upsertWaiter
        upsertWaiter = nil
        waiter?.resume()

        if shouldSuspendUpsert {
            try await withCheckedThrowingContinuation { continuation in
                upsertContinuation = continuation
            }
        }
        if let upsertError {
            throw upsertError
        }
        storage[session.id] = session
    }

    func fetch(id: UUID) async throws -> WorkoutSession? {
        storage[id]
    }

    func fetchAll() async throws -> [WorkoutSession] {
        if let fetchError {
            throw fetchError
        }
        return storage.values.sorted(by: WorkoutSession.chronologicalOrder)
    }

    func delete(id: UUID) async throws {
        storage.removeValue(forKey: id)
    }
}

@Suite("Training session coordinator workflow")
@MainActor
struct TrainingSessionCoordinatorTests {
    private func fixedDate(_ seconds: TimeInterval) -> @Sendable () -> Date {
        { Date(timeIntervalSince1970: seconds) }
    }

    @Test("AC-3: Keep applies chosen exercise, load, reps, and set target to the next workout")
    func keepTargetAppliesOnNextWorkoutStart() async {
        let coordinator = TrainingSessionCoordinator(now: fixedDate(1_760_000_000))
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Incline Press"
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 12
        coordinator.state.draft.rir = 1
        coordinator.logSet()
        await coordinator.finishWorkout()

        let recommended = coordinator.state.recommendation
        #expect(recommended?.action == .progressLoad)
        #expect(recommended?.target == TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 3))

        await coordinator.keepSuggestion()
        #expect(coordinator.state.isSuggestionKept)

        coordinator.startWorkout(isMinimumViableSession: false)
        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.exerciseName == "Incline Press")
        #expect(coordinator.state.draft.loadKg == 102.5)
        #expect(coordinator.state.draft.reps == 8)
        #expect(coordinator.state.draft.activeTarget == TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 3))
    }

    @Test("AC-3: Override adjusts load, reps, and sets on recovery recommendations and carries forward")
    func overrideVolumeOnRecoveryAndStartNext() async {
        let coordinator = TrainingSessionCoordinator(now: fixedDate(1_760_000_000))
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Deadlift"
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 10
        coordinator.state.draft.rir = 2
        coordinator.logSet()
        coordinator.state.soreness = 5
        coordinator.state.energy = 4
        await coordinator.finishWorkout()

        #expect(coordinator.state.recommendation?.action == .deload)
        #expect(coordinator.state.recommendation?.target == TrainingSetTarget(loadKg: 90, reps: 10, sets: 1))

        coordinator.beginOverride()
        #expect(coordinator.state.isOverriding)
        #expect(coordinator.state.overrideDraft == TrainingOverrideDraft(loadKg: 90, reps: 10, sets: 1))

        coordinator.state.overrideDraft.loadKg = 95
        coordinator.state.overrideDraft.reps = 8
        coordinator.state.overrideDraft.sets = 4
        await coordinator.applyOverride()

        #expect(!coordinator.state.isOverriding)
        #expect(coordinator.state.recommendation?.isOverridden == true)
        #expect(coordinator.state.recommendation?.target == TrainingSetTarget(loadKg: 95, reps: 8, sets: 4))

        coordinator.startWorkout(isMinimumViableSession: false)
        #expect(coordinator.state.draft.exerciseName == "Deadlift")
        #expect(coordinator.state.draft.loadKg == 95)
        #expect(coordinator.state.draft.reps == 8)
        #expect(coordinator.state.draft.activeTarget == TrainingSetTarget(loadKg: 95, reps: 8, sets: 4))
    }

    @Test("AC-3: Cancel override preserves the prior recommendation target and kept flag")
    func cancelOverridePreservesPriorTarget() async {
        let coordinator = TrainingSessionCoordinator(now: fixedDate(1_760_000_000))
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.loadKg = 80
        coordinator.state.draft.reps = 10
        coordinator.state.draft.rir = 2
        coordinator.logSet()
        await coordinator.finishWorkout()

        await coordinator.keepSuggestion()
        let beforeOverride = coordinator.state.recommendation

        coordinator.beginOverride()
        coordinator.state.overrideDraft.loadKg = 120
        coordinator.state.overrideDraft.reps = 5
        coordinator.state.overrideDraft.sets = 6
        coordinator.cancelOverride()

        #expect(!coordinator.state.isOverriding)
        #expect(coordinator.state.recommendation == beforeOverride)
        #expect(coordinator.state.isSuggestionKept)
        #expect(coordinator.state.overrideDraft.loadKg == beforeOverride?.target.loadKg)
        #expect(coordinator.state.overrideDraft.sets == beforeOverride?.target.sets)
    }

    @Test("AC-1: Edit, update, delete, undo, and discard work deterministically")
    func editUpdateDeleteUndoAndDiscard() async throws {
        let coordinator = TrainingSessionCoordinator(now: fixedDate(1_760_000_000))
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Overhead Press"
        coordinator.state.draft.loadKg = 50
        coordinator.state.draft.reps = 8
        coordinator.state.draft.rir = 2
        coordinator.logSet()

        let logged = try #require(coordinator.state.draft.sets.first)
        coordinator.editSet(logged)
        #expect(coordinator.state.draft.editingSetID == logged.id)
        #expect(coordinator.state.draft.sets.count == 1)

        coordinator.state.draft.reps = 11
        coordinator.logSet()
        #expect(coordinator.state.draft.editingSetID == nil)
        #expect(coordinator.state.draft.sets.count == 1)
        #expect(coordinator.state.draft.sets.first?.reps == 11)

        let updated = try #require(coordinator.state.draft.sets.first)
        coordinator.deleteSet(updated)
        #expect(coordinator.state.draft.sets.isEmpty)
        #expect(coordinator.state.canUndoDelete)

        coordinator.undoDelete()
        #expect(coordinator.state.draft.sets == [updated])

        await coordinator.discardWorkout()
        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.sets.isEmpty)
    }

    @Test("AC-1/2: Conflicting discard and set edits are blocked while finish is saving")
    func savingGuardsPreventDiscardAndEditRaces() async throws {
        let repository = ControlledWorkoutSessionRepository()
        await repository.configure(suspendUpsert: true)
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            now: fixedDate(1_760_000_000)
        )

        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.loadKg = 90
        coordinator.state.draft.reps = 8
        coordinator.logSet()
        let initialSet = try #require(coordinator.state.draft.sets.first)

        let saveTask = Task {
            await coordinator.finishWorkout()
        }
        await repository.waitUntilUpsertStarts()

        #expect(coordinator.state.isSaving)

        await coordinator.discardWorkout()
        coordinator.deleteSet(initialSet)
        coordinator.editSet(initialSet)
        coordinator.state.draft.reps = 15
        coordinator.logSet()
        coordinator.startWorkout(isMinimumViableSession: true)
        await coordinator.finishWorkout()

        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.sets == [initialSet])
        #expect(await repository.upsertCount == 1)

        await repository.resumeUpsert()
        await saveTask.value

        #expect(!coordinator.state.isSaving)
        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.finishedSession?.sets == [initialSet])
        #expect(coordinator.state.history.count == 1)
    }

    @Test("AC-2: History refresh failure after upsert keeps commit success distinct from save failure")
    func fetchFailureAfterUpsertStillCommitsSession() async {
        let repository = ControlledWorkoutSessionRepository()
        await repository.configure(fetchError: TestRepositoryFailure.fetchFailed)
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            now: fixedDate(1_760_000_000)
        )

        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 10
        coordinator.logSet()
        await coordinator.finishWorkout()

        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.sets.isEmpty)
        #expect(coordinator.state.finishedSession != nil)
        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.recommendation != nil)
        #expect(coordinator.state.validationMessage == nil)
        #expect(coordinator.state.refreshNotice == "Session saved, but history could not refresh.")
    }

    @Test("AC-2: Upsert failure preserves draft sets and reports save failure")
    func upsertFailurePreservesDraftSets() async {
        let repository = ControlledWorkoutSessionRepository()
        await repository.configure(upsertError: TestRepositoryFailure.upsertFailed)
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            now: fixedDate(1_760_000_000)
        )

        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 10
        coordinator.logSet()
        await coordinator.finishWorkout()

        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.sets.count == 1)
        #expect(coordinator.state.finishedSession == nil)
        #expect(coordinator.state
            .validationMessage == "Could not save the session. Your sets are still here.")
    }

    @Test("AC-3: Reopening the screen preserves a low-recovery deload across re-entry")
    func reopeningPreservesDeloadAcrossReentry() async {
        let repository = InMemoryWorkoutSessionRepository()
        let planRepository = InMemoryTrainingPlanRepository()

        let first = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: fixedDate(1_760_000_000)
        )
        first.startWorkout(isMinimumViableSession: false)
        first.state.draft.exerciseName = "Back Squat"
        first.state.draft.loadKg = 100
        first.state.draft.reps = 12
        first.state.draft.rir = 1
        first.logSet()
        first.state.soreness = 5
        first.state.energy = 1
        await first.finishWorkout()

        let reopened = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: fixedDate(1_760_010_000)
        )
        await reopened.loadHistory()

        #expect(reopened.state.recommendation?.action == .deload)
        #expect(
            reopened.state.recommendation?.target
                == TrainingSetTarget(loadKg: 90, reps: 12, sets: 1)
        )
        #expect(reopened.state.soreness == 5)
        #expect(reopened.state.energy == 1)
    }

    @Test("AC-3: Reopening the screen preserves a custom override and kept flag")
    func reopeningPreservesOverrideAndKeptState() async {
        let repository = InMemoryWorkoutSessionRepository()
        let planRepository = InMemoryTrainingPlanRepository()

        let first = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: fixedDate(1_760_000_000)
        )
        first.startWorkout(isMinimumViableSession: false)
        first.state.draft.loadKg = 100
        first.state.draft.reps = 12
        first.state.draft.rir = 1
        first.logSet()
        await first.finishWorkout()

        first.beginOverride()
        first.state.overrideDraft.loadKg = 85
        first.state.overrideDraft.reps = 10
        first.state.overrideDraft.sets = 4
        await first.applyOverride()
        await first.keepSuggestion()

        let reopened = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: fixedDate(1_760_020_000)
        )
        await reopened.loadHistory()

        #expect(reopened.state.recommendation?.isOverridden == true)
        #expect(
            reopened.state.recommendation?.target
                == TrainingSetTarget(loadKg: 85, reps: 10, sets: 4)
        )
        #expect(reopened.state.isSuggestionKept)
    }
}
