import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import UserNotifications

/// Background pattern scan and local event delivery from workout changes and Apple Health refreshes.
@MainActor
enum ClewProactiveNotifications {
    static let enabledKey = "clew.proactive.localNotifications"
    /// Stalled lifts the user was already told about, so they do not hold back other news.
    private static let announcedStallsKey = "clew.proactive.announcedStalls"
    private static let deliveredDayKey = "clew.proactive.lastLocalNotification"

    static func evaluate(health: HealthStore) async {
        do {
            let now = health.now()
            let sessions = try await TrainingSessionStore.localRepository.fetchAll()
            // The switch below only silences notifications. Clew shows what was found either way.
            let found = try await HiddenPatterns.unannounced(in: patterns(
                health: health, sessions: sessions, now: now
            ))
            let defaults = UserDefaults.standard
            let day = health.currentDayId
            guard
                defaults.bool(forKey: enabledKey),
                defaults.string(forKey: deliveredDayKey) != day,
                await SpindleNotification.isAllowed else { return }
            let stalled = ProactiveClewEngine.analyzeProgress(sessions: sessions, now: now).stalledExercises
            // A lift that moved again may be announced the next time it stalls.
            let announced = Set(defaults.stringArray(forKey: announcedStallsKey) ?? []).intersection(stalled)
            defaults.set(announced.sorted(), forKey: announcedStallsKey)
            let plans = try await ActivityPlanRepository.local.fetchAll()
            guard
                let news = news(
                    health: health,
                    hasNewStall: !announced.isSuperset(of: stalled),
                    plans: plans,
                    pattern: found,
                    now: now
                ),
                defaults.bool(forKey: enabledKey),
                defaults.string(forKey: deliveredDayKey) != day else { return }
            let content = SpindleNotification.content(title: news.title, body: news.body, link: .clew)
            if news == .pattern {
                content.userInfo[SpindleNotification.patternKey] = found?.id
            }
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "spindle.proactive." + day,
                content: content,
                trigger: nil
            ))
            defaults.set(day, forKey: deliveredDayKey)
            if news == .plateau {
                defaults.set(stalled, forKey: announcedStallsKey)
            }
            if news == .pattern, let found {
                HiddenPatterns.markAnnounced(found)
            }
        } catch {
            // A transient fetch or notification error leaves the next health event eligible for delivery.
            return
        }
    }

    /// The Lock Screen is public, so these name training but never sleep, stress or what a pattern is about.
    private enum News {
        case plateau, hardDay, pattern

        var title: String {
            switch self {
            case .plateau: "One lift has stalled"
            case .hardDay: "Training is planned today"
            case .pattern: "Clew found a pattern"
            }
        }

        var body: String {
            switch self {
            case .plateau: "Clew can suggest what to change next time."
            case .hardDay: "Clew can suggest a lighter session."
            case .pattern: "Two things you track seem to go together. Open Clew to see which."
            }
        }
    }

    private static func news(
        health: HealthStore,
        hasNewStall: Bool,
        plans: [PlannedActivityBlock],
        pattern: CorrelationFinding?,
        now: Date
    ) -> News? {
        if hasNewStall {
            return .plateau
        }
        let lowSleep = health.todaySnapshot?.sleep.map { $0.durationHours < 6 } == true
        let highStress = (health.todaySnapshot?.mood?.stressScore ?? 0) >= 4
        let gymPlannedToday = plans.contains {
            $0.activityKind == .gym && $0.endDate > now && health.calendar.isDateInToday($0.startDate)
        }
        if lowSleep, highStress, gymPlannedToday {
            return .hardDay
        }
        return pattern == nil ? nil : .pattern
    }

    private static func patterns(
        health: HealthStore, sessions: [WorkoutSession], now: Date
    ) async throws -> [CorrelationFinding] {
        let wellness = try await WellnessRoutineRepository.local.snapshot()
        return try await PatternScan.patterns(in: PatternFinder.Input(
            snapshots: health.snapshots,
            sessions: sessions,
            cardio: ConditioningSessionRepository.local.sessions(),
            caffeine: wellness.caffeineLogs,
            now: now,
            calendar: health.calendar
        ))
    }
}
