import Foundation
import SpindleDomain
import UserNotifications

extension RoutineReminderScheduler {
    /// A reminder put off for an hour goes away when its reason does.
    static func clearPutOff(_ plan: RoutineReminderPlan, now: Date, calendar: Calendar) async {
        let isPaused = plan.pauses.contains { $0.covers(now, calendar: calendar) }
        let hasMeasured = plan.measurements.checkIns.compactMap(\.completedAt)
            .contains { calendar.isDate($0, inSameDayAs: now) }
        let left = Set(plan.today.map(\.id))
        let center = UNUserNotificationCenter.current()
        let putOff = Set(identifiers.filter { $0 == SpindleNotification.laterID($0) })
        let over = await center.pendingNotificationRequests().filter { request in
            guard putOff.contains(request.identifier) else { return false }
            if request.identifier == SpindleNotification.laterID(measurementID) {
                return isPaused || hasMeasured
            }
            let step = request.content.userInfo[SpindleNotification.stepKey] as? String
            return isPaused || step.map(left.contains) != true
        }
        center.removePendingNotificationRequests(withIdentifiers: over.map(\.identifier))
    }
}
