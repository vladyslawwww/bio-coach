import Foundation
import SpindleDomain

extension DailyRoutineEvaluator {
    /// Nil when the step is due, because it repeats daily or its time has come.
    static func waiting(_ item: RoutineItem, context: EvaluationContext) -> EvaluatedRoutineItem? {
        let cadenceDays = item.kind == .bodyMeasurements
            ? context.input.measurements.schedule?.cadenceDays ?? item.cadenceDays
            : item.cadenceDays
        guard cadenceDays > 1 else { return nil }
        let latestAuto = doneDates(for: item.kind, input: context.input, thresholds: context.thresholds)
            .filter {
                DailyHealthSnapshot.dayIdentifier(for: $0, calendar: context.input.calendar)
                    < context.dayID
            }
            .max()
        let latestManual = latestManualCompletionDate(
            itemID: item.id,
            before: context.dayID,
            overrides: context.dayOverrides,
            calendar: context.input.calendar
        )
        let lastLoggedAt = [latestAuto, latestManual].compactMap(\.self).max()
        return cadenceNotDueStatus(
            item: item,
            cadenceDays: cadenceDays,
            lastLoggedAt: lastLoggedAt,
            referenceDate: context.input.referenceDate,
            calendar: context.input.calendar
        )
    }

    /// Computes calendar day differences using noon anchors so midnight DST transitions
    /// (e.g. America/Sao_Paulo) never undercount elapsed days.
    static func cadenceNotDueStatus(
        item: RoutineItem,
        cadenceDays: Int,
        lastLoggedAt: Date?,
        referenceDate: Date,
        calendar: Calendar
    ) -> EvaluatedRoutineItem? {
        guard let lastLoggedAt else { return nil }
        let elapsed = calendarDaysBetween(lastLoggedAt, and: referenceDate, calendar: calendar)
        guard elapsed >= 0, elapsed < cadenceDays else { return nil }
        let remaining = cadenceDays - elapsed
        return EvaluatedRoutineItem(
            item: item,
            status: .notDueYet(daysUntilDue: remaining),
            detailText: "Next in \(remaining)d"
        )
    }

    private static func calendarDaysBetween(_ from: Date, and to: Date, calendar: Calendar) -> Int {
        let fromNoon = noonAnchor(for: from, calendar: calendar)
        let toNoon = noonAnchor(for: to, calendar: calendar)
        return calendar.dateComponents([.day], from: fromNoon, to: toNoon).day ?? 0
    }

    private static func noonAnchor(for date: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var comps = DateComponents()
        comps.year = parts.year
        comps.month = parts.month
        comps.day = parts.day
        comps.hour = 12
        return calendar.date(from: comps) ?? date
    }

    static func dayDate(for dayID: String, calendar: Calendar) -> Date? {
        let parts = dayID.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = 12
        return calendar.date(from: comps)
    }

    private static func latestManualCompletionDate(
        itemID: String,
        before todayID: String,
        overrides: [String: RoutineDayOverride],
        calendar: Calendar
    ) -> Date? {
        let latestDayID = overrides.values
            .filter { $0.dayID < todayID && $0.completedItemIDs.contains(itemID) }
            .map(\.dayID)
            .max()
        return latestDayID.flatMap { dayDate(for: $0, calendar: calendar) }
    }
}
