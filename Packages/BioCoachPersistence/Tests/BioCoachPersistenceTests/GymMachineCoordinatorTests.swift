import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Gym machine training flow")
@MainActor
struct GymMachineCoordinatorTests {
    private func machine(_ id: String) -> GymMachineProfile {
        GymMachineProfile(
            id: id,
            name: id,
            exerciseName: "Chest Press",
            movementGroup: .push
        )
    }

    private func recommendation() -> TrainingRecommendation {
        TrainingRecommendation(
            exerciseName: "Chest Press",
            action: .calibrate,
            target: TrainingSetTarget(loadKg: nil, reps: 10, sets: 3),
            explanation: "Calibrate this exercise.",
            basedOnSessionCount: 0
        )
    }

    @Test("AC-1: workout entry saves identities and restores each machine's load")
    func machineLoadsRemainSeparate() async throws {
        let repository = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(repository: repository)
        let venue = TrainingVenueProfile(
            id: "gym-a",
            name: "Local gym",
            machines: [machine("press-a"), machine("press-b")]
        )
        await coordinator.updateVenuePreferences(TrainingVenuePreferences(
            venues: [venue],
            defaultVenueID: venue.id
        ))
        await coordinator.loadHistory()
        coordinator.startWorkout(isMinimumViableSession: false, venueID: venue.id)
        coordinator.selectDraftMachine("press-a")
        coordinator.state.draft.loadKg = 40
        coordinator.state.draft.reps = 12
        coordinator.logSet()
        coordinator.selectDraftMachine("press-b")
        coordinator.state.draft.loadKg = 70
        coordinator.state.draft.reps = 12
        coordinator.logSet()
        await coordinator.finishWorkout()

        let saved = try #require(try await repository.fetchAll().first)
        #expect(saved.sets.map(\.machineID) == ["press-a", "press-b"])
        #expect(saved.sets.map(\.venueID) == ["gym-a", "gym-a"])
        #expect(saved.sets.map(\.exerciseID) == ["chest-press", "chest-press"])
        #expect(saved.sets.map(\.loadKg) == [40, 70])
        coordinator.startWorkout(isMinimumViableSession: false, venueID: venue.id)
        coordinator.selectDraftMachine("press-b")
        #expect(coordinator.state.draft.loadKg == 72.5)
        coordinator.selectDraftMachine("press-a")
        #expect(coordinator.state.draft.loadKg == 42.5)
    }

    @Test("AC-1: repeated swaps learn a gym-only default with undo")
    func repeatedSwapDefaultIsVenueScopedAndReversible() async throws {
        let planRepository = InMemoryTrainingPlanRepository()
        let coordinator = TrainingSessionCoordinator(planRepository: planRepository)
        let venue = TrainingVenueProfile(
            id: "gym-a",
            name: "Local gym",
            machines: [machine("press-a"), machine("press-b")]
        )
        let otherVenue = TrainingVenueProfile(
            id: "gym-b",
            name: "Other gym",
            machines: [machine("press-c")]
        )
        await coordinator.updateVenuePreferences(TrainingVenuePreferences(
            venues: [venue, otherVenue], defaultVenueID: venue.id
        ))
        await coordinator.loadHistory()
        coordinator.state.recommendation = recommendation()
        coordinator.startWorkout(isMinimumViableSession: false, venueID: venue.id)
        coordinator.selectDraftMachine("press-a")
        await coordinator.swapDraftMachine(to: "press-b")
        await coordinator.swapDraftMachine(to: "press-b")
        await coordinator.swapDraftMachine(to: "press-b")

        let learned = coordinator.state.venuePreferences.venues[0].swapPreferences?.first
        #expect(learned?.selectionCount == 3)
        #expect(learned?.isDefault == true)
        #expect((coordinator.state.venuePreferences.venues[1].swapPreferences ?? []).isEmpty)
        let savedPlan = try await planRepository.load()
        #expect(savedPlan?.venuePreferences?.venues[0].swapPreferences?.first?.isDefault == true)
        await coordinator.discardWorkout()
        coordinator.state.recommendation = recommendation()
        coordinator.startWorkout(isMinimumViableSession: false, venueID: venue.id)
        #expect(coordinator.state.draft.machineID == "press-b")
        await coordinator.undoMachineSwapDefault(
            venueID: venue.id,
            exerciseID: "chest-press",
            originalMachineID: "press-a"
        )
        #expect(coordinator.state.venuePreferences.venues[0].swapPreferences?.first?.isDefault == false)
        let undonePlan = try await planRepository.load()
        #expect(undonePlan?.venuePreferences?.venues[0].swapPreferences?.first?.isDefault == false)
    }

    @Test("AC-1: machine description, stable IDs, and photo bytes survive local plan persistence")
    func machineDetailsSurviveFileReopen() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "BioCoach-machine-test-\(UUID().uuidString)")
        let repository = FileTrainingPlanRepository(file: directory.appending(path: "training-plan.json"))
        let machineProfile = GymMachineProfile(
            id: "press-a",
            name: "Plate-loaded press",
            description: "Seat 4, left row",
            exerciseName: "Chest Press",
            movementGroup: .push,
            photoData: Data([7, 8, 9])
        )
        let preferences = TrainingVenuePreferences(venues: [
            TrainingVenueProfile(id: "gym-a", name: "Local gym", machines: [machineProfile]),
        ])
        let snapshot = TrainingPlanSnapshot(
            lastSessionID: nil,
            feedback: .neutral,
            recommendation: nil,
            venuePreferences: preferences
        )

        try await repository.save(snapshot)
        let reopened = try await repository.load()
        let savedMachine = try #require(reopened?.venuePreferences?.venues.first?.machines?.first)
        #expect(savedMachine == machineProfile)
        try FileManager.default.removeItem(at: directory)
    }

    @Test("AC-1 (#67): venue preference saves serialize so failures never revert newer writes")
    func serializesVenuePreferenceSaves() async {
        let planRepository = SuspendingTrainingPlanRepository()
        let coordinator = TrainingSessionCoordinator(
            repository: InMemoryWorkoutSessionRepository(),
            planRepository: planRepository
        )
        let first = TrainingVenuePreferences(venues: [TrainingVenueProfile(id: "gym-a", name: "First")])
        let second = TrainingVenuePreferences(venues: [TrainingVenueProfile(id: "gym-b", name: "Second")])

        let firstTask = Task { await coordinator.updateVenuePreferences(first) }
        await planRepository.waitForSuspendedSave()

        let concurrentResult = await coordinator.updateVenuePreferences(second)
        #expect(concurrentResult == false)

        await planRepository.resumeSave(succeeding: false)
        let firstResult = await firstTask.value
        #expect(firstResult == false)
        #expect(coordinator.state.venuePreferences == TrainingVenuePreferences())

        let nextResult = await coordinator.updateVenuePreferences(second)
        #expect(nextResult == true)
        #expect(coordinator.state.venuePreferences == second)
    }
}

private actor SuspendingTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private var snapshot: TrainingPlanSnapshot?
    private var saveContinuation: CheckedContinuation<Bool, Never>?
    private var waiterContinuation: CheckedContinuation<Void, Never>?
    private var shouldSuspendNext = true

    func load() async throws -> TrainingPlanSnapshot? {
        snapshot
    }

    func save(_ snapshot: TrainingPlanSnapshot?) async throws {
        if shouldSuspendNext {
            shouldSuspendNext = false
            let succeeded = await withCheckedContinuation { (continuation: CheckedContinuation<
                Bool,
                Never
            >) in
                saveContinuation = continuation
                waiterContinuation?.resume()
                waiterContinuation = nil
            }
            if !succeeded {
                throw NSError(domain: "BioCoachTest", code: 1)
            }
        }
        self.snapshot = snapshot
    }

    func clear() async throws {
        snapshot = nil
    }

    func waitForSuspendedSave() async {
        if saveContinuation != nil {
            return
        }
        await withCheckedContinuation { continuation in
            waiterContinuation = continuation
        }
    }

    func resumeSave(succeeding: Bool) {
        saveContinuation?.resume(returning: succeeding)
        saveContinuation = nil
    }
}
