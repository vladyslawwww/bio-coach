public import BioCoachDomain
public import Foundation

/// Persists imported health snapshots by original HealthKit provenance, separately from check-ins.
public actor ImportedHealthSnapshotRepository {
    private struct History: Codable {
        var current: [DataSourceKind: [String: DailyHealthSnapshot]] = [:]
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func fetchAll(for source: DataSourceKind) throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        return sorted(history.current[source, default: [:]])
    }

    /// Replaces same-day evidence from this source, allowing HealthKit corrections to lower totals.
    public func replace(with snapshots: [DailyHealthSnapshot], for source: DataSourceKind) throws {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        var updated = history.current
        var records = updated[source, default: [:]]
        for snapshot in snapshots {
            records[snapshot.id] = snapshot
        }
        updated[source] = records
        guard updated != history.current else { return }
        try JSONFileStorage.write(History(current: updated), to: file)
    }

    public func removeAll(for source: DataSourceKind) throws {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        guard history.current[source] != nil else { return }
        var updated = history.current
        updated.removeValue(forKey: source)
        try JSONFileStorage.write(History(current: updated), to: file)
    }

    private func sorted(_ records: [String: DailyHealthSnapshot]) -> [DailyHealthSnapshot] {
        records.values.sorted { $0.id < $1.id }
    }
}
