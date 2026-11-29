public import BioCoachDomain
public import Foundation

/// Stores CSV totals separately from manual check-ins and Apple Health data.
public actor ImportedNutritionRepository {
    private struct History: Codable {
        var current: [String: DailyHealthSnapshot] = [:]
        var previous: [String: DailyHealthSnapshot]?
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func fetchAll() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        return sorted(history.current)
    }

    public func replace(with snapshots: [DailyHealthSnapshot]) throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        var updated = history.current
        for snapshot in snapshots where snapshot.nutrition?.source == .fitatuImport {
            updated[snapshot.id] = snapshot
        }
        if updated != history.current {
            try JSONFileStorage.write(History(current: updated, previous: history.current), to: file)
        }
        return sorted(updated)
    }

    /// Removes all retained Fitatu imports. Separate from disconnecting Fitatu; never removes other sources.
    public func removeAll() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        if history.current.isEmpty {
            return []
        }
        try JSONFileStorage.write(History(current: [:], previous: history.current), to: file)
        return []
    }

    public func undo() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        guard let previous = history.previous else {
            return sorted(history.current)
        }
        try JSONFileStorage.write(History(current: previous), to: file)
        return sorted(previous)
    }

    private func sorted(_ snapshots: [String: DailyHealthSnapshot]) -> [DailyHealthSnapshot] {
        snapshots.values.sorted { $0.id < $1.id }
    }
}
