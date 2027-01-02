import SpindleSync
import Synchronization

/// What the user allows during a test run.
final class NutrientAccess: Sendable {
    let allowed = Mutex(Set<String>())

    func allow(_ nutrients: Set<String>) {
        allowed.withLock { $0 = nutrients }
    }
}

actor HealthRecordWriterSpy: HealthRecordWriting {
    private(set) var log: [String] = []
    private(set) var planned: [Set<String>] = []
    private var error: HealthSyncError?
    private var failingValue: Int?
    private var hook: (@Sendable () async -> Void)?
    nonisolated let access = NutrientAccess()

    nonisolated func allowedNutrients() -> Set<String> {
        access.allowed.withLock { $0 }
    }

    nonisolated func nutrients(in record: HealthWriteRecord) -> Set<String> {
        guard let facts = record.food?.facts else { return [] }
        return Set(["Energy"] + facts.nutrients.keys.map(\.rawValue))
    }

    /// Fails every call, or only those for one value.
    func fail(with error: HealthSyncError?, for value: Int? = nil) {
        self.error = error
        failingValue = value
    }

    func onNextCall(_ hook: @escaping @Sendable () async -> Void) {
        self.hook = hook
    }

    func writeSpindleRecord(
        _ record: HealthWriteRecord, planned: Set<String>
    ) async throws -> Set<String> {
        self.planned.append(planned)
        return try await run("write", record).intersection(planned)
    }

    func deleteSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String> {
        try await run("delete", record)
    }

    private func run(_ change: String, _ record: HealthWriteRecord) async throws -> Set<String> {
        let before = allowedNutrients()
        let marker = Int(record.food?.facts.energyKcal ?? record.value ?? 0)
        log.append("\(change) \(marker)")
        let pending = hook
        hook = nil
        await pending?()
        try failIfAsked(marker)
        return before.intersection(allowedNutrients())
    }

    private func failIfAsked(_ marker: Int) throws {
        if let error, failingValue.map({ $0 == marker }) ?? true {
            throw error
        }
    }
}
