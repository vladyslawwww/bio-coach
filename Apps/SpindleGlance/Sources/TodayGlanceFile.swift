import Foundation
import SpindleDomain

/// Where the app leaves the coming days for its widgets and watch faces to read.
struct TodayGlanceFile {
    static let shared = Self(
        url: FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.vladyslawwww.spindle")?
            .appending(path: "glance.plist")
    )

    let url: URL?

    func load() -> [TodayGlance] {
        guard let url else { return [] }
        do {
            return try PropertyListDecoder().decode([TodayGlance].self, from: Data(contentsOf: url))
        } catch {
            return []
        }
    }

    func day(_ date: Date, calendar: Calendar) -> TodayGlance? {
        let id = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        return load().first { $0.dayID == id }
    }

    /// Reports whether anything changed, so widgets are only redrawn when they have to be.
    func save(_ days: [TodayGlance]) throws -> Bool {
        guard let url, load() != days else { return false }
        try PropertyListEncoder().encode(days).write(to: url, options: .atomic)
        return true
    }
}
