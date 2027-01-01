import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Saved gyms and what they cost")
@MainActor
struct GymSettingsRepositoryTests {
    private let noon = Date(timeIntervalSince1970: 1_760_000_000)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gyms-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await body(folder)
        try FileManager.default.removeItem(at: folder)
    }

    @Test("Gyms, machines with their photos, and the fee survive reopening")
    func reopening() async throws {
        try await withFolder { folder in
            let press = GymMachineProfile(
                id: "press-a",
                name: "Plate-loaded press",
                description: "Seat 4, left row",
                exerciseName: "Chest Press",
                movementGroup: .push,
                photoData: Data([7, 8, 9])
            )
            let settings = GymSettings(
                venues: [TrainingVenueProfile(id: "gym-a", name: "Local gym", machines: [press])],
                defaultVenueID: "gym-a",
                monthlyFee: 120
            )
            let file = folder.appending(path: "gyms.json")
            let workouts = InMemoryWorkoutSessionRepository()
            let first = TrainingSessionCoordinator(
                repository: workouts, gymRepository: GymSettingsRepository(file: file)
            )
            await first.loadHistory()
            #expect(first.state.gyms == GymSettings())
            #expect(await first.updateGyms(settings))
            let logged = try await first.logDirectSet(
                DirectSetInput(exerciseName: "Chest Press", loadKg: 40, reps: 12, machineID: "press-a"),
                on: noon,
                calendar: calendar
            )
            #expect(logged.session.venueID == "gym-a")
            #expect(logged.set.machineID == "press-a")

            let reopened = TrainingSessionCoordinator(
                repository: workouts, gymRepository: GymSettingsRepository(file: file)
            )
            await reopened.loadHistory()
            #expect(reopened.state.gyms == settings)
            let cost = reopened.state.gymROI(now: noon, calendar: calendar, currencyCode: "PLN")
            #expect(cost.visitsInPeriod == 1)
            #expect(cost.costPerVisit == 120)
            let nextMonth = noon.addingTimeInterval(31 * 86400)
            #expect(reopened.state.gymROI(now: nextMonth, calendar: calendar, currencyCode: "PLN")
                .visitsInPeriod == 0)
        }
    }

    @Test("A change that cannot be saved is put back")
    func failedSave() async throws {
        try await withFolder { folder in
            let parent = folder.appending(path: "blocked")
            let file = parent.appending(path: "gyms.json")
            let blocked = TrainingSessionCoordinator(gymRepository: GymSettingsRepository(file: file))
            await blocked.loadHistory()
            try Data().write(to: parent)
            #expect(await !blocked.updateGyms(GymSettings(monthlyFee: 30)))
            #expect(blocked.state.gyms == GymSettings())
            #expect(!blocked.state.isSaving)
        }
    }

    @Test("A damaged gym file leaves workouts usable and is never overwritten")
    func damagedFile() async throws {
        try await withFolder { folder in
            let file = folder.appending(path: "gyms.json")
            let damage = Data("not json".utf8)
            try damage.write(to: file)
            let coordinator = TrainingSessionCoordinator(gymRepository: GymSettingsRepository(file: file))
            await coordinator.loadHistory()
            #expect(coordinator.state.mode == .live)
            #expect(!coordinator.state.isLoading)
            #expect(await !coordinator.updateGyms(GymSettings(monthlyFee: 30)))
            #expect(try Data(contentsOf: file) == damage)
        }
    }

    @Test("A second change waits its turn instead of overwriting the first")
    func oneChangeAtATime() async {
        let coordinator = TrainingSessionCoordinator()
        #expect(await !coordinator.updateGyms(GymSettings(monthlyFee: 30)))
        await coordinator.loadHistory()
        coordinator.state.isSaving = true
        #expect(await !coordinator.updateGyms(GymSettings(monthlyFee: 30)))
        #expect(coordinator.state.gyms.monthlyFee == 0)
        coordinator.state.isSaving = false
        #expect(await coordinator.updateGyms(GymSettings(monthlyFee: 30)))
        #expect(coordinator.state.gyms.monthlyFee == 30)
    }

    @Test("Loading twice at once reads the saved workouts once")
    func simultaneousLoads() async throws {
        let set = try ExerciseSetLog(
            exerciseName: "Back Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let saved = WorkoutSession(startedAt: noon, durationMinutes: 45, sets: [set])
        let coordinator = TrainingSessionCoordinator(
            repository: InMemoryWorkoutSessionRepository(initial: [saved])
        )
        async let first: Void = coordinator.loadHistory()
        async let second: Void = coordinator.loadHistory()
        _ = await (first, second)
        #expect(coordinator.state.history == [saved])
        #expect(!coordinator.state.isLoading)
    }
}
