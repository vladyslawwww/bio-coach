import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private actor ControlledTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private var snapshot: TrainingPlanSnapshot?
    private var loadContinuation: CheckedContinuation<Void, Never>?
    private var loadWaiter: CheckedContinuation<Void, Never>?
    private var hasEnteredLoad = false
    private var shouldSuspendLoad = false

    init(initial: TrainingPlanSnapshot? = nil, suspendLoad: Bool = false) {
        snapshot = initial
        shouldSuspendLoad = suspendLoad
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
        return snapshot
    }
}

private func savedBandRowExercise() -> TrainingExerciseDefinition {
    TrainingExerciseDefinition(
        id: "saved-band-row",
        name: "One-arm band row",
        primaryMuscle: "Back",
        secondaryMuscles: ["Biceps"],
        equipment: ["cables"],
        cues: ["Pull elbow toward hip"],
        stimulus: .pull,
        loadType: .externalLoad,
        loadEntry: .perSide,
        loadIncrementKg: 1.25
    )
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

    private func venuePreferencesFixture() -> TrainingVenuePreferences {
        TrainingVenuePreferences(
            memberships: [
                GymMembershipProfile(
                    id: "club-a",
                    name: "Club A",
                    monthlyFee: 100,
                    currencyCode: "PLN"
                ),
                GymMembershipProfile(
                    id: "club-b",
                    name: "Club B",
                    monthlyFee: 60,
                    currencyCode: "PLN"
                ),
            ],
            venues: [
                TrainingVenueProfile(
                    id: "usual",
                    name: "Usual",
                    equipment: ["rack"],
                    equipmentCategory: .gym,
                    eligibilityByMembershipID: ["club-a": .eligible, "club-b": .uncertain]
                ),
                TrainingVenueProfile(
                    id: "trial",
                    name: "Trial",
                    equipment: ["cables"],
                    equipmentCategory: .bands,
                    eligibilityByMembershipID: ["club-a": .uncertain, "club-b": .eligible]
                ),
            ],
            defaultMembershipID: "club-a",
            defaultVenueID: "usual",
            explorationFrequencySessions: 3,
            suggestsTrials: true,
            adaptsToVenueEquipment: true,
            exerciseLibrary: [savedBandRowExercise()],
            preferredDemoSources: ["Coach A", "Coach B"]
        )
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

    @Test("AC-1: a confirmed trial visit persists its venue, membership, and configurable ROI")
    func confirmedTrialVisitPersistsForMatchingMembership() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_760_000_000)
        let planRepository = InMemoryTrainingPlanRepository()
        let workoutRepository = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(
            repository: workoutRepository,
            planRepository: planRepository,
            now: { fixedNow }
        )
        let preferences = venuePreferencesFixture()
        await coordinator.loadHistory()
        await coordinator.updateVenuePreferences(preferences)
        coordinator.startWorkout(isMinimumViableSession: false, venueID: "trial")
        coordinator.state.draft.loadKg = 24
        coordinator.state.draft.reps = 10
        coordinator.logSet()
        coordinator.setDraftMembershipEligibility("club-b", confirmed: true)
        await coordinator.finishWorkout()

        let period = DateInterval(start: fixedNow.addingTimeInterval(-3600), duration: 7200)
        let membershipB = try #require(preferences.memberships.first { $0.id == "club-b" })
        let roiB = GymMembershipROI.from(
            sessions: coordinator.state.history,
            membership: membershipB,
            period: period
        )
        #expect(coordinator.state.history.first?.venueID == "trial")
        #expect(coordinator.state.history.first?.confirmedEligibleMembershipIDs == ["club-b"])
        #expect(roiB.visitsInPeriod == 1)
        #expect(roiB.costPerVisit == 60)
        #expect(coordinator.state.venuePreferences.defaultVenueID == "usual")

        let reopened = TrainingSessionCoordinator(
            repository: workoutRepository,
            planRepository: planRepository,
            now: { fixedNow.addingTimeInterval(3600) }
        )
        await reopened.loadHistory()
        #expect(reopened.state.venuePreferences == preferences)
        #expect(reopened.state.history.first?.venueID == "trial")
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
        await coordinator.discardWorkout()
        #expect(!coordinator.state.draft.isActive)
        #expect(coordinator.state.recommendation?.target == savedTarget)
        #expect(coordinator.state.recommendation?.isOverridden == true)
        #expect(coordinator.state.isSuggestionKept)
    }
}
