import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private enum TestPlanLoadError: Error {
    case readFailed
}

private actor ControlledTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private var snapshot: TrainingPlanSnapshot?
    private var loadContinuation: CheckedContinuation<Void, Never>?
    private var loadWaiter: CheckedContinuation<Void, Never>?
    private var hasEnteredLoad = false
    private var shouldSuspendLoad = false
    private var remainingLoadFailures: Int
    private(set) var saveCount = 0

    init(
        initial: TrainingPlanSnapshot? = nil,
        suspendLoad: Bool = false,
        failLoadAttempts: Int = 0
    ) {
        snapshot = initial
        shouldSuspendLoad = suspendLoad
        remainingLoadFailures = failLoadAttempts
    }

    func storedSnapshot() -> TrainingPlanSnapshot? {
        snapshot
    }

    func waitUntilLoadStarts() async {
        if hasEnteredLoad {
            return
        }
        await withCheckedContinuation { continuation in
            loadWaiter = continuation
        }
    }

    func resumeLoad() {
        let continuation = loadContinuation
        loadContinuation = nil
        continuation?.resume()
    }

    func save(_ plan: TrainingPlanSnapshot?) async throws {
        saveCount += 1
        snapshot = plan
    }

    func load() async throws -> TrainingPlanSnapshot? {
        hasEnteredLoad = true
        let waiter = loadWaiter
        loadWaiter = nil
        waiter?.resume()

        if shouldSuspendLoad {
            await withCheckedContinuation { continuation in
                loadContinuation = continuation
            }
        }
        if remainingLoadFailures > 0 {
            remainingLoadFailures -= 1
            throw TestPlanLoadError.readFailed
        }
        return snapshot
    }
}

@Suite("Training session coordinator ROI, persistence, and load coordination")
@MainActor
struct TrainingCoordinatorPersistenceTests {
    private func savedFixture() throws -> (WorkoutSession, TrainingPlanSnapshot) {
        let sessionID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000077"))
        let savedSet = try ExerciseSetLog(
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
            sets: [savedSet]
        )
        let target = TrainingSetTarget(loadKg: 85, reps: 10, sets: 4)
        let plan = TrainingPlanSnapshot(
            lastSessionID: sessionID,
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 3),
            recommendation: TrainingRecommendation(
                exerciseName: "Back Squat",
                action: .reduceVolume,
                target: target,
                explanation: "Custom override.",
                basedOnSessionCount: 1,
                isOverridden: true
            ),
            isSuggestionKept: true,
            monthlyFee: 150
        )
        return (session, plan)
    }

    @Test("AC-2: Home MVS contributes zero gym visits while gym MVS contributes one")
    func homeMVSContributesZeroGymVisitsWhileGymMVSContributesOne() async {
        let fixedNow = Date(timeIntervalSince1970: 1_760_000_000)
        let coordinator = TrainingSessionCoordinator(now: { fixedNow })
        await coordinator.updateMonthlyFee(120)

        coordinator.startWorkout(isMinimumViableSession: true, isGymVisit: false)
        coordinator.state.draft.loadKg = 0
        coordinator.state.draft.reps = 12
        coordinator.logSet()
        await coordinator.finishWorkout()

        let afterHomeMVS = coordinator.state.gymROI(now: fixedNow, currencyCode: "PLN")
        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.history.first?.isGymVisit == false)
        #expect(afterHomeMVS.visitsInPeriod == 0)
        #expect(afterHomeMVS.costPerVisit == nil)

        coordinator.startWorkout(isMinimumViableSession: true, isGymVisit: true)
        coordinator.state.draft.loadKg = 60
        coordinator.state.draft.reps = 10
        coordinator.logSet()
        await coordinator.finishWorkout()

        let afterGymMVS = coordinator.state.gymROI(now: fixedNow, currencyCode: "PLN")
        #expect(coordinator.state.history.count == 2)
        #expect(afterGymMVS.visitsInPeriod == 1)
        #expect(afterGymMVS.costPerVisit == 120)
    }

    @Test("AC-2: Configured monthly gym fee survives reopen with a fresh store and recalculates ROI")
    func configuredMonthlyFeePersistsAcrossFreshCoordinatorAndStore() async {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        let workoutFile = directory.appending(path: "workouts.json")
        let planFile = directory.appending(path: "training-plan.json")
        let fixedNow = Date(timeIntervalSince1970: 1_760_000_000)

        let first = TrainingSessionCoordinator(
            repository: FileWorkoutSessionRepository(file: workoutFile),
            planRepository: FileTrainingPlanRepository(file: planFile),
            now: { fixedNow }
        )
        first.startWorkout(isMinimumViableSession: false, isGymVisit: true)
        first.state.draft.loadKg = 90
        first.state.draft.reps = 8
        first.logSet()
        await first.finishWorkout()
        await first.updateMonthlyFee(120)
        #expect(first.state.gymROI(now: fixedNow, currencyCode: "PLN").costPerVisit == 120)

        let reopened = TrainingSessionCoordinator(
            repository: FileWorkoutSessionRepository(file: workoutFile),
            planRepository: FileTrainingPlanRepository(file: planFile),
            now: { fixedNow.addingTimeInterval(3600) }
        )
        await reopened.loadHistory()
        #expect(reopened.state.monthlyFee == 120)
        #expect(reopened.state.gymROI(now: fixedNow, currencyCode: "PLN").costPerVisit == 120)

        reopened.startWorkout(isMinimumViableSession: false, isGymVisit: true)
        reopened.logSet()
        await reopened.finishWorkout()

        let third = TrainingSessionCoordinator(
            repository: FileWorkoutSessionRepository(file: workoutFile),
            planRepository: FileTrainingPlanRepository(file: planFile),
            now: { fixedNow.addingTimeInterval(7200) }
        )
        await third.loadHistory()
        let updatedROI = third.state.gymROI(now: fixedNow, currencyCode: "PLN")
        #expect(third.state.monthlyFee == 120)
        #expect(updatedROI.visitsInPeriod == 2)
        #expect(updatedROI.costPerVisit == 60)
    }

    @Test("AC-3: Starting during a suspended plan load waits and applies the loaded target")
    func startingDuringSuspendedPlanLoadCoordinatesAndAppliesLoadedTarget() async throws {
        let (savedSession, savedPlan) = try savedFixture()
        let savedTarget = try #require(savedPlan.recommendation?.target)
        let repository = InMemoryWorkoutSessionRepository(initial: [savedSession])
        let planRepository = ControlledTrainingPlanRepository(initial: savedPlan, suspendLoad: true)
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: { Date(timeIntervalSince1970: 1_760_050_000) }
        )

        let loadTask = Task { await coordinator.loadHistory() }
        await planRepository.waitUntilLoadStarts()
        #expect(coordinator.state.isLoading)
        #expect(coordinator.state.recommendation == nil)

        coordinator.startWorkout(isMinimumViableSession: false)
        #expect(!coordinator.state.draft.isActive)

        let startTask = Task { await coordinator.startWorkoutWhenReady(isMinimumViableSession: false) }
        await Task.yield()
        #expect(!coordinator.state.draft.isActive)

        await planRepository.resumeLoad()
        await loadTask.value
        await startTask.value

        #expect(!coordinator.state.isLoading)
        #expect(coordinator.state.monthlyFee == 150)
        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.exerciseName == "Back Squat")
        #expect(coordinator.state.draft.loadKg == 85)
        #expect(coordinator.state.draft.reps == 10)
        #expect(coordinator.state.draft.activeTarget == savedTarget)
        #expect(coordinator.state.recommendation == nil)

        coordinator.logSet()
        coordinator.discardWorkout()
        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.recommendation?.target == savedTarget)
        #expect(coordinator.state.recommendation?.isOverridden == true)
        #expect(coordinator.state.isSuggestionKept)
    }

    private func deloadFixture() throws -> (WorkoutSession, TrainingPlanSnapshot) {
        let sessionID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000088"))
        let savedSet = try ExerciseSetLog(
            exerciseName: "Back Squat",
            loadKg: 100,
            reps: 12,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let savedSession = WorkoutSession(
            id: sessionID,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 45,
            sets: [savedSet]
        )
        let deloadTarget = TrainingSetTarget(loadKg: 90, reps: 12, sets: 1)
        let savedPlan = TrainingPlanSnapshot(
            lastSessionID: sessionID,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 1),
            recommendation: TrainingRecommendation(
                exerciseName: "Back Squat",
                action: .deload,
                target: deloadTarget,
                explanation: "Recovery is clearly low.",
                basedOnSessionCount: 1
            ),
            isSuggestionKept: true,
            monthlyFee: 120
        )
        return (savedSession, savedPlan)
    }

    @Test("AC-2/3: Plan load failure enters recoverable error state without overwriting saved plan or fee")
    func planLoadFailureRecoversOnRetryAndPreservesDeloadAndFee() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_760_050_000)
        let (savedSession, savedPlan) = try deloadFixture()
        let deloadTarget = try #require(savedPlan.recommendation?.target)
        let repository = InMemoryWorkoutSessionRepository(initial: [savedSession])
        let planRepository = ControlledTrainingPlanRepository(initial: savedPlan, failLoadAttempts: 1)
        let coordinator = TrainingSessionCoordinator(
            repository: repository,
            planRepository: planRepository,
            now: { fixedNow }
        )

        await coordinator.loadHistory()
        #expect(coordinator.state.mode == .error)
        #expect(coordinator.state.errorMessage != nil)
        #expect(!coordinator.hasLoadedHistory)
        #expect(coordinator.state.recommendation == nil)

        coordinator.startWorkout(isMinimumViableSession: false)
        await coordinator.startWorkoutWhenReady(isMinimumViableSession: false)
        await coordinator.updateMonthlyFee(0)
        #expect(!coordinator.state.draft.isActive)
        #expect(await planRepository.saveCount == 0)
        #expect(await planRepository.storedSnapshot() == savedPlan)

        await coordinator.retry()
        #expect(coordinator.state.mode == .live)
        #expect(coordinator.state.errorMessage == nil)
        #expect(coordinator.hasLoadedHistory)
        #expect(coordinator.state.monthlyFee == 120)
        #expect(coordinator.state.recommendation?.action == .deload)
        #expect(coordinator.state.recommendation?.target == deloadTarget)
        #expect(coordinator.state.isSuggestionKept)

        coordinator.startWorkout(isMinimumViableSession: false)
        #expect(coordinator.state.draft.loadKg == 90)
        #expect(coordinator.state.draft.activeTarget == deloadTarget)

        coordinator.logSet()
        await coordinator.finishWorkout()
        #expect(coordinator.state.finishedSession?.sets.first?.loadKg == 90)
        #expect(coordinator.state.monthlyFee == 120)
        #expect(await planRepository.storedSnapshot()?.monthlyFee == 120)
        #expect(coordinator.state.gymROI(now: fixedNow, currencyCode: "PLN").costPerVisit == 60)
    }
}

extension TrainingSessionCoordinatorTests {
    @Test("AC-3: Starting MVS from a kept 3-set plan caps active sets to 2 and discard restores 3 sets")
    func startingMVSFromKeptFullPlanCapsActiveSetsAndDiscardRestoresFullTarget() async {
        let coordinator = TrainingSessionCoordinator(now: { Date(timeIntervalSince1970: 1_760_000_000) })
        coordinator.startWorkout(isMinimumViableSession: false)
        coordinator.state.draft.exerciseName = "Back Squat"
        coordinator.state.draft.loadKg = 100
        coordinator.state.draft.reps = 12
        coordinator.state.draft.rir = 1
        coordinator.logSet()
        await coordinator.finishWorkout()

        let fullTarget = TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 3)
        #expect(coordinator.state.recommendation?.target == fullTarget)

        await coordinator.keepSuggestion()
        #expect(coordinator.state.isSuggestionKept)

        coordinator.startWorkout(isMinimumViableSession: true)
        #expect(coordinator.state.draft.isActive)
        #expect(coordinator.state.draft.isMinimumViableSession)
        #expect(coordinator.state.draft.activeTarget == TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 2))
        #expect(
            (coordinator.state.draft.activeTarget?.sets ?? 0)
                <= TrainingProgressionEngine.minimumViableSetCount
        )

        coordinator.discardWorkout()
        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.recommendation?.target == fullTarget)
        #expect(coordinator.state.isSuggestionKept)
    }
}
