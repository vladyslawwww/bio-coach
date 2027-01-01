import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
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
        guard
            defaults.string(forKey: deliveredDayKey) != day,
            await SpindleNotification.isAllowed else { return }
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
            // The Lock Screen is public, so this names training but never sleep or stress.
            let content = plateau
                ? SpindleNotification.content(
                    title: "One lift has stalled",
                    body: "Coach can suggest what to change next time.",
                    link: .coach
                )
                : SpindleNotification.content(
                    title: "Training is planned today",
                    body: "Coach can suggest a lighter session.",
                    link: .coach
                )
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "spindle.proactive." + day,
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
