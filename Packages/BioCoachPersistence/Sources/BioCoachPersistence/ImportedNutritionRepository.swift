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
        try sorted(read().current)
    }

    public func replace(with snapshots: [DailyHealthSnapshot]) throws -> [DailyHealthSnapshot] {
        let history = try read()
        var updated = history.current
        for snapshot in snapshots where snapshot.nutrition?.source == .fitatuImport {
            updated[snapshot.id] = snapshot
        }
        if updated != history.current {
            try write(History(current: updated, previous: history.current))
        }
        return sorted(updated)
    }

    /// Removes all retained Fitatu imports. Separate from disconnecting Fitatu; never removes other sources.
    public func removeAll() throws -> [DailyHealthSnapshot] {
        let history = try read()
        if history.current.isEmpty {
            return []
        }
        try write(History(current: [:], previous: history.current))
        return []
    }

    public func undo() throws -> [DailyHealthSnapshot] {
        let history = try read()
        guard let previous = history.previous else {
            return sorted(history.current)
        }
        try write(History(current: previous))
        return sorted(previous)
    }

    private func sorted(_ snapshots: [String: DailyHealthSnapshot]) -> [DailyHealthSnapshot] {
        snapshots.values.sorted { $0.id < $1.id }
    }

    private func read() throws -> History {
        do {
            return try JSONDecoder().decode(History.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return History()
        }
    }

    private func write(_ history: History) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let options: Data.WritingOptions
        #if os(iOS)
            options = [.atomic, .completeFileProtection]
        #else
            options = [.atomic]
        #endif
        try JSONEncoder().encode(history).write(to: file, options: options)
    }
}
