import Foundation

/// The pinned importer admits only sanctioned OpenIPF raw SBD results in tested
/// categories. Individual drug-test outcomes are not available in OpenPowerlifting.
public struct CompetitionArchive: Sendable {
    public enum Lift: String, CaseIterable, Sendable {
        case squat = "Squat"
        case bench = "Bench press"
        case deadlift = "Deadlift"
    }

    public struct Entry: Decodable, Hashable, Sendable {
        public let date: String
        public let meet: String
        public let sex: String
        public let age: Int
        public let band: String
        public let category: String
        public let weight: Double
        public let squat: Double
        public let bench: Double
        public let deadlift: Double

        public func best(_ lift: Lift) -> Double {
            switch lift {
            case .squat: squat
            case .bench: bench
            case .deadlift: deadlift
            }
        }
    }

    public struct Placement: Sendable {
        public let sample: Int
        public let below: Int
        public let equal: Int
    }

    public let entries: [Entry]

    public static func load() async throws -> Self {
        guard let url = Bundle.module.url(forResource: "OpenIPF", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
        return Self(entries: entries)
    }

    /// Revision-scoped position in the filtered archive. No athlete identifier is stored.
    public func entry(reference: String) -> Entry? {
        let prefix = "a3d94123-"
        guard
            reference.hasPrefix(prefix),
            let row = Int(reference.dropFirst(prefix.count)), row >= 1,
            entries.indices.contains(row - 1) else { return nil }
        return entries[row - 1]
    }

    public func reference(for entry: Entry) -> String? {
        entries.firstIndex(of: entry).map { "a3d94123-\($0 + 1)" }
    }

    /// Count entries, including the selected result. Keep ties explicit instead of interpolating ranks.
    public func placement(of selected: Entry?, lift: Lift) -> Placement? {
        guard let selected, entries.contains(selected) else { return nil }
        let peers = entries.filter {
            $0.sex == selected.sex && $0.band == selected.band && $0.category == selected.category
        }
        guard peers.count >= 100 else { return nil }
        let value = selected.best(lift)
        return Placement(
            sample: peers.count,
            below: peers.count { $0.best(lift) < value },
            equal: peers.count { $0.best(lift) == value }
        )
    }
}
