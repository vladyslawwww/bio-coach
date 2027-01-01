import Foundation
import SpindleDomain

extension RoutineReminderScheduler {
    static func nextMeasurement(
        _ plan: RoutineReminderPlan,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        let measurements = plan.measurements
        guard measurements.schedule != nil || plan.config.item(kind: .bodyMeasurements)?.isEnabled == true
        else { return nil }
        let latest = measurements.checkIns.compactMap(\.completedAt).filter { $0 <= now }.max()
        let today = calendar.startOfDay(for: now)
        let cadence = measurements.schedule?.cadenceDays ?? plan.config.measurementCadenceDays
        let due = latest.flatMap {
            calendar.date(
                byAdding: .day,
                value: cadence,
                to: calendar.startOfDay(for: $0)
            )
        } ?? today
        let minute = measurements.schedule?.minuteOfDay ?? plan.config.morningStartHour * 60
        let pauseEnds = plan.pauses.map(\.lastDay).max().map { calendar.startOfDay(for: $0) } ?? today
        let first = max(today, due)
        let pausedDays = calendar.dateComponents([.day], from: first, to: pauseEnds).day ?? 0
        for offset in 0 ... max(0, pausedDays) + 7 {
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: first),
                measurements.schedule?.isScheduled(on: day, calendar: calendar) != false,
                !plan.pauses.contains(where: { $0.covers(day, calendar: calendar) }),
                let time = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day),
                time > now
            else { continue }
            return time
        }
        return nil
    }
}
