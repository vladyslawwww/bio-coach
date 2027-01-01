import Foundation
public import SpindleDomain

/// One tracked number in words: today's value, what is usual, and the change.
public struct DailyNumber: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let value: String
    public let context: String
    public let change: String?

    init(id: String, title: String, value: String, context: String, change: String? = nil) {
        self.id = id
        self.title = title
        self.value = value
        self.context = context
        self.change = change
    }
}

/// Today's sleep, heart, activity, food, weight and caffeine, next to the last 7 days.
public struct DailyNumbers: Equatable, Sendable {
    public let all: [DailyNumber]

    public init(input: HistoricalAnalytics3DEngine.Input, goals: PillarGoalThresholds) {
        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: input.calendar)
        let today = input.healthSnapshots.first { $0.id == todayID }
        let end = input.calendar.startOfDay(for: input.referenceDate)
        let start = input.calendar.date(byAdding: .day, value: -6, to: end) ?? end
        let week = input.healthSnapshots.filter {
            (start ... end).contains(input.calendar.startOfDay(for: $0.day))
        }
        all = Self.recovery(today: today, week: week, goals: goals) + Self.lifestyle(
            today: today,
            input: input
        )
    }

    public subscript(id: String) -> DailyNumber? {
        all.first { $0.id == id }
    }
}
