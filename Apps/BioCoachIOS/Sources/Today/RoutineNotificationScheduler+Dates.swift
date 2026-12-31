import BioCoachDomain
import Foundation

extension RoutineNotificationScheduler {
    static func nextMeasurement(
        config: DailyRoutineConfig,
        measurements: MeasurementCheckInSnapshot,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        let latest = measurements.checkIns.compactMap(\.completedAt).filter { $0 <= now }.max()
        let today = calendar.startOfDay(for: now)
        let cadence = measurements.schedule?.cadenceDays ?? config.measurementCadenceDays
        let due = latest.flatMap {
            calendar.date(
                byAdding: .day,
                value: cadence,
                to: calendar.startOfDay(for: $0)
            )
        } ?? today
        let minute = measurements.schedule?.minuteOfDay ?? config.morningStartHour * 60
        let first = max(today, due)
        for offset in 0 ... 7 {
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: first),
                measurements.schedule?.isScheduled(on: day, calendar: calendar) != false,
                let time = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day),
                time > now
            else { continue }
            return time
        }
        return nil
    }
}
