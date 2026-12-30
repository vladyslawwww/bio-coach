import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Direct FitNotes set logging persistence")
@MainActor
struct DirectWorkoutLoggingTests {
    private let dayOne = Date(timeIntervalSince1970: 1_765_000_000)

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test("Appends sets to the same day session, updates sets, and removes empty sessions on delete")
    func directLogUpdateAndDeleteRoundTrip() async throws {
        let repo = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(repository: repo, now: { dayOne })
        await coordinator.loadHistory()

        let first = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 80, reps: 8, rir: 2, note: "Smooth"),
            on: dayOne,
            calendar: utc
        )
        let second = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 82.5, reps: 6, rir: 1),
            on: dayOne.addingTimeInterval(120),
            calendar: utc
        )
        #expect(first.session.id == second.session.id)
        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.history[0].sets.count == 2)

        _ = try await coordinator.updateDirectSet(
            sessionID: first.session.id,
            setID: first.set.id,
            input: DirectSetInput(
                exerciseName: "Bench Press",
                loadKg: 85,
                reps: 8,
                rir: 1,
                note: "Felt strong"
            )
        )
        #expect(coordinator.state.history[0].sets[0].loadKg == 85)
        #expect(coordinator.state.history[0].sets[0].note == "Felt strong")

        try await coordinator.deleteDirectSet(sessionID: first.session.id, setID: first.set.id)
        #expect(coordinator.state.history[0].sets.count == 1)

        try await coordinator.deleteDirectSet(sessionID: first.session.id, setID: second.set.id)
        #expect(coordinator.state.history.isEmpty)
        #expect(try await repo.fetchAll().isEmpty)
    }

    @Test("Restores deleted set with original session metadata and replaces edited set verbatim")
    func undoRestoresExactSetAndSessionMetadata() async throws {
        let repo = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(repository: repo, now: { dayOne })
        await coordinator.loadHistory()

        let logged = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 80, reps: 8, rir: 2, note: nil),
            on: dayOne,
            calendar: utc
        )
        _ = try await coordinator.updateDirectSet(
            sessionID: logged.session.id,
            setID: logged.set.id,
            input: DirectSetInput(exerciseName: "Bench Press", loadKg: 85, reps: 8, rir: 1, note: "Added")
        )
        #expect(coordinator.state.history[0].sets[0].note == "Added")

        _ = try await coordinator.replaceDirectSet(logged.set, inSessionID: logged.session.id)
        #expect(coordinator.state.history[0].sets[0].note == nil)
        #expect(coordinator.state.history[0].sets[0].loadKg == 80)

        let deletedTemplate = coordinator.state.history[0]
        try await coordinator.deleteDirectSet(sessionID: logged.session.id, setID: logged.set.id)
        #expect(coordinator.state.history.isEmpty)

        try await coordinator.restoreDirectSet(logged.set, templateSession: deletedTemplate)
        #expect(coordinator.state.history.count == 1)
        #expect(coordinator.state.history[0].durationMinutes == deletedTemplate.durationMinutes)
        #expect(coordinator.state.history[0].sets.map(\.id) == [logged.set.id])

        let second = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Bench Press", loadKg: 82.5, reps: 6, rir: 1),
            on: dayOne,
            calendar: utc
        )
        let twoSetTemplate = coordinator.state.history[0]
        try await coordinator.deleteDirectSet(sessionID: logged.session.id, setID: logged.set.id)
        try await coordinator.restoreDirectSet(logged.set, templateSession: twoSetTemplate, atIndex: 0)
        #expect(coordinator.state.history[0].sets.map(\.id) == [logged.set.id, second.set.id])
    }

    @Test("Serializes overlapping direct saves so concurrent writes never lose sets")
    func overlappingDirectSavesPreserveAllSets() async throws {
        let seedSet = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let seedSession = WorkoutSession(startedAt: dayOne, durationMinutes: 20, sets: [seedSet])
        let repo = SuspendedUpsertWorkoutRepository(initial: [seedSession])
        let coordinator = TrainingSessionCoordinator(repository: repo, now: { dayOne })
        await coordinator.loadHistory()

        let taskA = Task {
            try await coordinator.logDirectSet(
                DirectSetInput(exerciseName: "Bench Press", loadKg: 82.5, reps: 8),
                on: dayOne,
                calendar: utc
            )
        }
        await repo.waitForFirstSuspendedUpsert()
        let taskB = Task {
            try await coordinator.logDirectSet(
                DirectSetInput(exerciseName: "Bench Press", loadKg: 85, reps: 6),
                on: dayOne,
                calendar: utc
            )
        }
        await repo.releaseFirstUpsert()

        _ = try await taskA.value
        _ = try await taskB.value
        let stored = try await repo.fetchAll()
        #expect(stored.count == 1)
        #expect(stored[0].sets.count == 3)
        #expect(stored[0].sets.map(\.loadKg) == [80, 82.5, 85])
    }

    @Test("Marks new direct-logged session as MVS when DirectSetInput specifies isMinimumViableSession")
    func directLogPreservesMinimumViableSessionFlag() async throws {
        let repo = InMemoryWorkoutSessionRepository()
        let coordinator = TrainingSessionCoordinator(repository: repo, now: { dayOne })
        await coordinator.loadHistory()

        let logged = try await coordinator.logDirectSet(
            DirectSetInput(
                exerciseName: "Bench Press",
                loadKg: 80,
                reps: 8,
                isMinimumViableSession: true
            ),
            on: dayOne,
            calendar: utc
        )
        #expect(logged.session.isMinimumViableSession)
        #expect(coordinator.state.history[0].isMinimumViableSession)

        // Logging an MVS set after an earlier regular session on the same day creates a separate MVS session.
        let dayTwo = dayOne.addingTimeInterval(86400)
        let regular = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Squat", loadKg: 100, reps: 5, isMinimumViableSession: false),
            on: dayTwo,
            calendar: utc
        )
        let laterMVS = try await coordinator.logDirectSet(
            DirectSetInput(exerciseName: "Row", loadKg: 70, reps: 10, isMinimumViableSession: true),
            on: dayTwo.addingTimeInterval(3600),
            calendar: utc
        )
        #expect(!regular.session.isMinimumViableSession)
        #expect(laterMVS.session.isMinimumViableSession)
        #expect(regular.session.id != laterMVS.session.id)
    }
}

private actor SuspendedUpsertWorkoutRepository: WorkoutSessionRepositoryProtocol {
    private var sessions: [WorkoutSession]
    private var pausedFirst = false
    private var firstArrived: CheckedContinuation<Void, Never>?
    private var firstResume: CheckedContinuation<Void, Never>?

    init(initial: [WorkoutSession]) {
        sessions = initial
    }

    func fetchAll() async throws -> [WorkoutSession] {
        sessions
    }

    func fetch(id: UUID) async throws -> WorkoutSession? {
        sessions.first { $0.id == id }
    }

    func upsert(_ session: WorkoutSession) async throws {
        if !pausedFirst {
            pausedFirst = true
            firstArrived?.resume()
            firstArrived = nil
            await withCheckedContinuation { continuation in
                firstResume = continuation
            }
        }
        if let idx = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[idx] = session
        } else {
            sessions.append(session)
        }
    }

    func delete(id: UUID) async throws {
        sessions.removeAll { $0.id == id }
    }

    func waitForFirstSuspendedUpsert() async {
        if pausedFirst {
            return
        }
        await withCheckedContinuation { continuation in
            firstArrived = continuation
        }
    }

    func releaseFirstUpsert() {
        firstResume?.resume()
        firstResume = nil
    }
}
