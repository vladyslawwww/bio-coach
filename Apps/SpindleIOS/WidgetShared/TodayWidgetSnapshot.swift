import Foundation

struct TodayWidgetSnapshot: Codable, Equatable {
    static let widgetKind = "SpindleToday"

    static var sharedFile: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.vladyslawwww.spindle")?
            .appending(path: "today-widget.plist")
    }

    struct Summary: Codable, Equatable {
        struct Step: Codable, Equatable {
            let id: String
            let title: String
        }

        let steps: [Step]
        let pillarStatuses: [Bool]
        let streakWeeks: Int
    }

    private let dayStart: Date
    private let action: TodayWidgetLink
    var summary: Summary?

    init(date: Date, calendar: Calendar, hasCheckIn: Bool, hasWorkout: Bool) {
        dayStart = calendar.startOfDay(for: date)
        if hasCheckIn {
            action = hasWorkout ? .today : .training
        } else {
            action = .checkIn
        }
    }

    static func action(for date: Date, calendar: Calendar, snapshot: Self?) -> TodayWidgetLink {
        guard let snapshot, snapshot.dayStart == calendar.startOfDay(for: date) else { return .checkIn }
        return snapshot.action
    }

    func summary(for date: Date, calendar: Calendar) -> Summary? {
        dayStart == calendar.startOfDay(for: date) ? summary : nil
    }

    /// Removes finished steps and reports whether that emptied today's list.
    mutating func removeSteps(_ ids: Set<String>, on date: Date, calendar: Calendar) -> Bool {
        guard let summary = summary(for: date, calendar: calendar) else { return false }
        let steps = summary.steps.filter { !ids.contains($0.id) }
        self.summary = Summary(
            steps: steps,
            pillarStatuses: summary.pillarStatuses,
            streakWeeks: summary.streakWeeks
        )
        return steps.isEmpty && !summary.steps.isEmpty
    }

    static func load(from file: URL?) -> Self? {
        guard let file else { return nil }
        do {
            return try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: file))
        } catch {
            return nil
        }
    }

    func writeIfChanged(to file: URL) throws -> Bool {
        guard Self.load(from: file) != self else { return false }
        try PropertyListEncoder().encode(self).write(to: file, options: .atomic)
        return true
    }
}
