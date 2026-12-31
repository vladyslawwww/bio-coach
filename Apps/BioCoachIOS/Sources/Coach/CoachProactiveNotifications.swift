import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation
import UserNotifications

/// Local event delivery from workout changes and Apple Health refreshes.
@MainActor
enum CoachProactiveNotifications {
    static let enabledKey = "coach.proactive.localNotifications"
    private static let deliveredDayKey = "coach.proactive.lastLocalNotification"

    static func evaluate(health: HealthStore) async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: enabledKey) else { return }
        let day = health.currentDayId
        guard defaults.string(forKey: deliveredDayKey) != day else { return }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard [.authorized, .provisional, .ephemeral].contains(status) else { return }
        do {
            async let sessions = TrainingSessionStore.localRepository.fetchAll()
            async let plans = ActivityPlanRepository.local.fetchAll()
            let evidence = try await (sessions, plans)
            let now = health.now()
            let lowSleep = health.todaySnapshot?.sleep.map { $0.durationHours < 6 } == true
            let highStress = (health.todaySnapshot?.mood?.stressScore ?? 0) >= 4
            let gymPlannedToday = evidence.1.contains { item in
                item.activityKind == .gym && item.endDate > now && health.calendar
                    .isDateInToday(item.startDate)
            }
            let plateau = ProactiveCoachEngine.analyzeProgress(sessions: evidence.0, now: now)
                .stalledExercises.isEmpty == false
            guard
                lowSleep && highStress && gymPlannedToday || plateau, defaults.bool(forKey: enabledKey),
                defaults.string(forKey: deliveredDayKey) != day else { return }
            let content = UNMutableNotificationContent()
            content.title = "Bio-Coach"
            content.body = "Coach has a training check-in for you."
            try await center.add(UNNotificationRequest(
                identifier: "biocoach.proactive." + day,
                content: content,
                trigger: nil
            ))
            defaults.set(day, forKey: deliveredDayKey)
        } catch {
            // A transient fetch or notification error leaves the next health event eligible for delivery.
            return
        }
    }
}
