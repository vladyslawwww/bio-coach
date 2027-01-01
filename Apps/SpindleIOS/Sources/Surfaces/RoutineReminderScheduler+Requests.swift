import Foundation
import SpindleDomain
import UserNotifications

extension RoutineReminderScheduler {
    /// Every reminder this plan may need. A missing request means the old one has to go.
    static func requests(
        _ plan: RoutineReminderPlan, finishedSlots: Set<RoutineSlot>, now: Date, calendar: Calendar
    ) -> [(String, UNNotificationRequest?)] {
        let today = calendar.component(.weekday, from: now)
        let routine = slots.flatMap { slot in
            (1 ... 7).map { weekday in
                let id = RoutineReminders.identifier(for: slot, weekday: weekday)
                let isToday = weekday == today
                let steps = (isToday ? plan.today : plan.everyDay).filter { $0.slot == slot }
                let hour = slot == .morning ? plan.config.morningStartHour : plan.config.eveningStartHour
                guard
                    !(isToday && finishedSlots.contains(slot)),
                    let content = content(for: steps, in: slot),
                    let reminder = WeeklyReminder(
                        weekday: weekday, hour: hour, pauses: plan.pauses, after: now, calendar: calendar
                    )
                else { return (id, nil as UNNotificationRequest?) }
                let trigger = RoutineReminders.trigger(
                    reminder, weekday: weekday, hour: hour, calendar: calendar
                )
                return (id, UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
        return routine + [(measurementID, measurementRequest(plan, now: now, calendar: calendar))]
    }

    /// Names one thing to start with. The rest stays a number, so the reminder never reads as a backlog.
    static func content(for steps: [TodayGlance.Step], in slot: RoutineSlot) -> UNNotificationContent? {
        guard let first = steps.first else { return nil }
        let when = slot == .morning ? "this morning" : "tonight"
        let body = switch steps.count {
        case 1: "The only thing on your list \(when)."
        case 2: "Then \(steps[1].title)."
        default: "\(steps.count - 1) more \(when), whenever you get to them."
        }
        return SpindleNotification.content(
            title: "First up: \(first.title)", body: body, link: .list, about: first
        )
    }

    private static func measurementRequest(
        _ plan: RoutineReminderPlan, now: Date, calendar: Calendar
    ) -> UNNotificationRequest? {
        guard let date = nextMeasurement(plan, now: now, calendar: calendar) else { return nil }
        return UNNotificationRequest(
            identifier: measurementID,
            content: SpindleNotification.content(
                title: "Measuring day", body: "A weigh-in or the tape takes two minutes.", link: .body
            ),
            trigger: UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                repeats: false
            )
        )
    }
}
