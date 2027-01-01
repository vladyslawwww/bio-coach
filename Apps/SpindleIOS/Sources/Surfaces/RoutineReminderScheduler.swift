import ActivityKit
import Foundation
import SpindleAnalytics
import SpindleDomain
import UserNotifications

struct RoutineReminderPlan: Equatable {
    let config: DailyRoutineConfig
    let measurements: MeasurementCheckInSnapshot
    let finishedSlots: Set<RoutineSlot>
    let pauses: [RoutinePause]
    /// What is still left today.
    let today: [TodayGlance.Step]
    /// What comes back every day.
    let everyDay: [TodayGlance.Step]

    init(archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input) {
        let evaluation = DailyRoutineEvaluator.evaluate(archive: archive, input: input)
        let supplements = input.wellnessSnapshot.supplements
        config = archive.config
        measurements = input.measurements
        finishedSlots = evaluation.finishedSlots
        pauses = input.wellnessSnapshot.routinePauses
        today = evaluation.items.filter(\.status.isDueNow).map {
            TodayGlance.Step($0, supplements: supplements)
        }
        everyDay = config.items.filter { $0.isEnabled && $0.cadenceDays == 1 }.map {
            TodayGlance.Step(.init(item: $0, status: .due, detailText: ""), supplements: supplements)
        }
    }
}

@MainActor
enum RoutineReminderScheduler {
    static let enabledKey = "spindle.routine.notifications"
    static let measurementID = "spindle.routine.measurement"
    private static let slots: [RoutineSlot] = [.morning, .evening]
    private static var identifiers: [String] {
        let ids = slots.flatMap(RoutineReminders.identifiers) + [measurementID]
        return ids + ids.map(SpindleNotification.laterID)
    }

    static func setEnabled(_ enabled: Bool, requestPermission: Bool = true) async -> Bool {
        do {
            if enabled, try await !hasPermission(requesting: requestPermission) {
                return false
            }
        } catch { return false }
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        if enabled {
            slots.forEach(RoutineReminders.undoDismissal)
        } else {
            await clearAll()
        }
        return true
    }

    static func clearAll() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        await RoutineLockScreen.end()
    }

    private static func hasPermission(requesting: Bool) async throws -> Bool {
        if requesting {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [
                .alert,
                .sound,
            ])
        }
        return await SpindleNotification.isAllowed
    }

    static func sync(_ plan: RoutineReminderPlan, now: Date, calendar: Calendar) async {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }
        await SpindleNotification.registerCategories(finishing: plan.today + plan.everyDay)
        let doneToday = plan.finishedSlots.union(RoutineReminders.dismissedSlots(on: now, calendar: calendar))
        do {
            for (id, request) in requests(plan, finishedSlots: doneToday, now: now, calendar: calendar) {
                guard !Task.isCancelled, UserDefaults.standard.bool(forKey: enabledKey) else { return }
                if let request {
                    try await center.add(request)
                } else {
                    center.removePendingNotificationRequests(withIdentifiers: [id])
                }
            }
            for slot in doneToday {
                RoutineReminders.clear(slot, on: now, calendar: calendar)
            }
        } catch {
            // The next sync retries transient scheduling failures.
            return
        }
    }

    /// Every reminder this plan may need. A missing request means the old one has to go.
    private static func requests(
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
            title: "First up: \(first.title)", body: body, link: .list, finishing: first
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
