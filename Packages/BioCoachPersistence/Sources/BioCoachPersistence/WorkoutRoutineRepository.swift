public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for reusable FitNotes-style workout routines.
public protocol WorkoutRoutineRepositoryProtocol: Sendable {
    func loadAll() async throws -> [WorkoutRoutine]
    func save(_ routine: WorkoutRoutine) async throws
    func delete(id: UUID) async throws
    func replaceAll(_ routines: [WorkoutRoutine]) async throws
}

/// Deterministic in-memory workout routine store for tests, previews, and scenarios.
public actor InMemoryWorkoutRoutineRepository: WorkoutRoutineRepositoryProtocol {
    private var routines: [WorkoutRoutine]

    public init(initial: [WorkoutRoutine] = []) {
        routines = initial
    }

    public func loadAll() async throws -> [WorkoutRoutine] {
        routines.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ routine: WorkoutRoutine) async throws {
        if let index = routines.firstIndex(where: { $0.id == routine.id }) {
            routines[index] = routine
        } else {
            routines.append(routine)
        }
    }

    public func delete(id: UUID) async throws {
        routines.removeAll { $0.id == id }
    }

    public func replaceAll(_ routines: [WorkoutRoutine]) async throws {
        self.routines = routines
    }
}

/// Atomically persists workout routines on device with complete file protection.
public actor FileWorkoutRoutineRepository: WorkoutRoutineRepositoryProtocol {
    private let store: AtomicJSONFileStore<[WorkoutRoutine]>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileWorkoutRoutineRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("BioCoach", isDirectory: true)
            .appendingPathComponent("workout-routines.json")
        return FileWorkoutRoutineRepository(file: file)
    }

    public func loadAll() throws -> [WorkoutRoutine] {
        try (store.read() ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ routine: WorkoutRoutine) throws {
        var current = try store.read() ?? []
        if let index = current.firstIndex(where: { $0.id == routine.id }) {
            current[index] = routine
        } else {
            current.append(routine)
        }
        try store.write(current)
    }

    public func delete(id: UUID) throws {
        var current = try store.read() ?? []
        current.removeAll { $0.id == id }
        try store.write(current)
    }

    public func replaceAll(_ routines: [WorkoutRoutine]) throws {
        try store.write(routines)
    }
}
