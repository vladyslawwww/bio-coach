import Foundation

struct TodayWidgetSnapshot: Codable, Equatable {
    static let widgetKind = "BioCoachToday"

    static var sharedFile: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.dev.biocoach.ios")?
            .appending(path: "today-widget.plist")
    }

    private let dayStart: Date
    private let action: TodayWidgetLink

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
