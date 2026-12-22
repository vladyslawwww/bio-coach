import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func reservationKey(for session: StarterWeekSession, in week: StarterWeek) -> String {
        [
            "starter-week",
            week.reservationID?.uuidString ?? week.label,
            String(session.id),
            session.dayLabel,
            session.focus,
            session.exerciseName,
            String(session.target.sets),
            String(session.target.reps),
            session.target.loadKg.map { String($0) } ?? "unspecified-load",
        ].joined(separator: "|")
    }

    func availableSlot(
        for dayLabel: String,
        now: Date,
        calendar: Calendar,
        busy: [DateInterval]
    ) -> DateInterval? {
        guard let dayNumber = weekdayNumber(for: dayLabel) else { return nil }
        let today = calendar.startOfDay(for: now)
        let currentDay = calendar.component(.weekday, from: today)
        let offset = (dayNumber - currentDay + 7) % 7
        guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
        var open = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: day) ?? day
        let close = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day) ?? day
        if open < now {
            let minutes = ceil(now.timeIntervalSince(open) / 900)
            open = open.addingTimeInterval(minutes * 900)
        }
        if open >= close {
            return nil
        }
        let end = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day) ?? day
        let dayBusy = busy.filter { $0.start < end && $0.end > open }
        return CalendarSlotFinder().find(
            in: DateInterval(start: open, end: end),
            busy: dayBusy,
            duration: 3600,
            buffer: 600
        )
    }

    private func weekdayNumber(for dayLabel: String) -> Int? {
        [
            "sunday": 1,
            "monday": 2,
            "tuesday": 3,
            "wednesday": 4,
            "thursday": 5,
            "friday": 6,
            "saturday": 7,
        ][dayLabel.lowercased()]
    }
}
