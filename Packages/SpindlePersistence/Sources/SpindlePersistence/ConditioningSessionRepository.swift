public import Foundation
public import SpindleDomain

public actor ConditioningSessionRepository {
    public static let local = ConditioningSessionRepository(
        file: URL.applicationSupportDirectory.appending(path: "Spindle/conditioning.json")
    )

    private let store: AtomicJSONFileStore<[ConditioningSession]>?
    private var memory: [ConditioningSession] = []

    public init(file: URL?, initial: [ConditioningSession] = []) {
        store = file.map { AtomicJSONFileStore(file: $0) }
        memory = initial
    }

    public func sessions() throws -> [ConditioningSession] {
        let records = try store?.read() ?? memory
        return records.sorted { $0.startedAt > $1.startedAt }
    }

    public func save(_ session: ConditioningSession) throws {
        let records = try sessions().filter { $0.id != session.id } + [session]
        try replace(records)
    }

    public func remove(_ id: UUID) throws -> ConditioningSession? {
        let records = try sessions()
        guard let prior = records.first(where: { $0.id == id }) else { return nil }
        try replace(records.filter { $0.id != id })
        return prior
    }

    private func replace(_ values: [ConditioningSession]) throws {
        if let store {
            try store.write(values)
        } else {
            memory = values
        }
    }
}
