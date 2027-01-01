public import Foundation
public import SpindleDomain

/// Local-first persistence contract for AI harness chat threads.
public protocol ClewConversationRepositoryProtocol: Sendable {
    func loadThreads() async throws -> [ClewChatThread]
    func save(_ thread: ClewChatThread) async throws
    func delete(id: UUID) async throws
}

/// Deterministic in-memory chat thread store for tests and previews.
public actor InMemoryClewConversationRepository: ClewConversationRepositoryProtocol {
    private var threads: [ClewChatThread]

    public init(initial: [ClewChatThread] = []) {
        threads = initial
    }

    public func loadThreads() async throws -> [ClewChatThread] {
        threads.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ thread: ClewChatThread) async throws {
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
public actor FileClewConversationRepository: ClewConversationRepositoryProtocol {
    private let store: AtomicJSONFileStore<[ClewChatThread]>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileClewConversationRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("Spindle", isDirectory: true)
            .appendingPathComponent("clew-threads.json")
        return FileClewConversationRepository(file: file)
    }

    public func loadThreads() throws -> [ClewChatThread] {
        try (store.read() ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ thread: ClewChatThread) throws {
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

/// Local-first persistence contract for Clew's long-term memory notes.
public protocol ClewMemoryRepositoryProtocol: Sendable {
    func loadMemories() async throws -> [ClewMemoryNote]
    func save(_ note: ClewMemoryNote) async throws
    func delete(id: UUID) async throws
}

/// Deterministic in-memory store for Clew's long-term memories.
public actor InMemoryClewMemoryRepository: ClewMemoryRepositoryProtocol {
    private var notes: [ClewMemoryNote]

    public init(initial: [ClewMemoryNote] = []) {
        notes = initial
    }

    public func loadMemories() async throws -> [ClewMemoryNote] {
        notes.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ note: ClewMemoryNote) async throws {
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

/// Atomically persists Clew's long-term memories on device.
public actor FileClewMemoryRepository: ClewMemoryRepositoryProtocol {
    private let store: AtomicJSONFileStore<[ClewMemoryNote]>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileClewMemoryRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("Spindle", isDirectory: true)
            .appendingPathComponent("clew-memories.json")
        return FileClewMemoryRepository(file: file)
    }

    public func loadMemories() throws -> [ClewMemoryNote] {
        try (store.read() ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ note: ClewMemoryNote) throws {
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
