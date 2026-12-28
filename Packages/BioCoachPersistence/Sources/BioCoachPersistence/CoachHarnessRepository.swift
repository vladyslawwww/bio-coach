public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for AI harness chat threads.
public protocol CoachConversationRepositoryProtocol: Sendable {
    func loadThreads() async throws -> [CoachChatThread]
    func save(_ thread: CoachChatThread) async throws
    func delete(id: UUID) async throws
}

/// Deterministic in-memory chat thread store for tests and previews.
public actor InMemoryCoachConversationRepository: CoachConversationRepositoryProtocol {
    private var threads: [CoachChatThread]

    public init(initial: [CoachChatThread] = []) {
        threads = initial
    }

    public func loadThreads() async throws -> [CoachChatThread] {
        threads.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ thread: CoachChatThread) async throws {
        if let index = threads.firstIndex(where: { $0.id == thread.id }) {
            threads[index] = thread
        } else {
            threads.append(thread)
        }
    }

    public func delete(id: UUID) async throws {
        threads.removeAll { $0.id == id }
    }
}

/// Atomically persists AI harness chat threads on device.
public actor FileCoachConversationRepository: CoachConversationRepositoryProtocol {
    private let store: AtomicJSONFileStore<[CoachChatThread]>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileCoachConversationRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("BioCoach", isDirectory: true)
            .appendingPathComponent("coach-threads.json")
        return FileCoachConversationRepository(file: file)
    }

    public func loadThreads() throws -> [CoachChatThread] {
        try (store.read() ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ thread: CoachChatThread) throws {
        var current = try store.read() ?? []
        if let index = current.firstIndex(where: { $0.id == thread.id }) {
            current[index] = thread
        } else {
            current.append(thread)
        }
        try store.write(current)
    }

    public func delete(id: UUID) throws {
        var current = try store.read() ?? []
        current.removeAll { $0.id == id }
        try store.write(current)
    }
}

/// Local-first persistence contract for long-term AI coach memory notes.
public protocol CoachMemoryRepositoryProtocol: Sendable {
    func loadMemories() async throws -> [CoachMemoryNote]
    func save(_ note: CoachMemoryNote) async throws
    func delete(id: UUID) async throws
}

/// Deterministic in-memory store for long-term AI coach memories.
public actor InMemoryCoachMemoryRepository: CoachMemoryRepositoryProtocol {
    private var notes: [CoachMemoryNote]

    public init(initial: [CoachMemoryNote] = []) {
        notes = initial
    }

    public func loadMemories() async throws -> [CoachMemoryNote] {
        notes.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ note: CoachMemoryNote) async throws {
        guard !note.content.isEmpty else { return }
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = note
        } else {
            notes.append(note)
        }
    }

    public func delete(id: UUID) async throws {
        notes.removeAll { $0.id == id }
    }
}

/// Atomically persists long-term AI coach memories on device.
public actor FileCoachMemoryRepository: CoachMemoryRepositoryProtocol {
    private let store: AtomicJSONFileStore<[CoachMemoryNote]>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileCoachMemoryRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("BioCoach", isDirectory: true)
            .appendingPathComponent("coach-memories.json")
        return FileCoachMemoryRepository(file: file)
    }

    public func loadMemories() throws -> [CoachMemoryNote] {
        try (store.read() ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ note: CoachMemoryNote) throws {
        guard !note.content.isEmpty else { return }
        var current = try store.read() ?? []
        if let index = current.firstIndex(where: { $0.id == note.id }) {
            current[index] = note
        } else {
            current.append(note)
        }
        try store.write(current)
    }

    public func delete(id: UUID) throws {
        var current = try store.read() ?? []
        current.removeAll { $0.id == id }
        try store.write(current)
    }
}
