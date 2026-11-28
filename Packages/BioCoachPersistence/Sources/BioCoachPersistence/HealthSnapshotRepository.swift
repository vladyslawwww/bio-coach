public import BioCoachDomain
import Foundation

/// Local-first persistence contract implemented by SwiftData+CloudKit in production and in-memory in tests.
public protocol HealthSnapshotRepositoryProtocol: Sendable {
    func upsert(_ snapshot: DailyHealthSnapshot) async throws
    func fetch(id: String) async throws -> DailyHealthSnapshot?
    func fetchAll() async throws -> [DailyHealthSnapshot]
    func delete(id: String) async throws
}

/// Deterministic in-memory repository for fast unit tests and previews.
public actor InMemoryHealthSnapshotRepository: HealthSnapshotRepositoryProtocol {
    private var storage: [String: DailyHealthSnapshot] = [:]

    public init(initial: [DailyHealthSnapshot] = []) {
        for item in initial {
            storage[item.id] = item
        }
    }

    public func upsert(_ snapshot: DailyHealthSnapshot) async throws {
        storage[snapshot.id] = snapshot
    }

    public func fetch(id: String) async throws -> DailyHealthSnapshot? {
        storage[id]
    }

    public func fetchAll() async throws -> [DailyHealthSnapshot] {
        storage.values.sorted { $0.day < $1.day }
    }

    public func delete(id: String) async throws {
        storage.removeValue(forKey: id)
    }
}
