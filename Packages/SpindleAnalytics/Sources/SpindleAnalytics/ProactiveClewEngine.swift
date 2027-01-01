public import Foundation
public import SpindleDomain

/// Pure deterministic engine surfacing calendar conflicts, plateaus, and recovery nudges for Clew.
public enum ProactiveClewEngine {
    public static func signals(
        sessions: [WorkoutSession],
        snapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        busyWindows: [CalendarBusyWindow],
        patterns: [CorrelationFinding] = [],
        now: Date
    ) -> [ProactiveClewSignal] {
        var found: [ProactiveClewSignal] = []
        if let conflict = detectCalendarConflict(plans: plans, busyWindows: busyWindows, now: now) {
            found.append(conflict)
        }
        if let recovery = detectRecoverySignal(snapshots: snapshots, now: now) {
            found.append(recovery)
        }
        let report = analyzeProgress(sessions: sessions, now: now)
        if let stalled = report.stalledExercises.first {
            found.append(ProactiveClewSignal(
                id: "plateau-\(stalled.lowercased())",
                kind: .progressPlateau,
                title: "\(stalled) stalled",
                detail: "Flat Est. 1RM across your last 3 sessions.",
                prompt: "Analyze my \(stalled) progression and adjust my routine to break the plateau.",
                priority: 70
            ))
        }
        let upcomingPlans = plans.filter { $0.endDate > now }
        if upcomingPlans.isEmpty, !sessions.isEmpty {
            found.append(ProactiveClewSignal(
                id: "plan-week",
                kind: .weekPlanning,
                title: "No sessions scheduled",
                detail: "Let Clew plan your week around your calendar.",
                prompt: "Check my calendar and schedule workouts this week matching my training style.",
                priority: 50
            ))
        }
        if let pattern = patterns.first {
            found.append(ProactiveClewSignal(
                id: "pattern-\(pattern.id)",
                kind: .pattern,
                title: pattern.title,
                detail: "\(pattern.detail) \(pattern.daysCompared) days compared. "
                    + "It is a link, not proof of a cause.",
                prompt: "Look at the link you found between \(pattern.title.lowercased()). "
                    + "What else could explain it, and what small change could I try this week?",
                // Above a stalled lift, which stays for weeks and cannot be dismissed.
                priority: 75,
                patternID: pattern.id
            ))
        }
        return found.sorted { $0.priority > $1.priority }
    }

    private static func detectCalendarConflict(
        plans: [PlannedActivityBlock],
        busyWindows: [CalendarBusyWindow],
        now: Date
    ) -> ProactiveClewSignal? {
        let upcoming = plans.filter { $0.endDate > now }.sorted { $0.startDate < $1.startDate }
        for plan in upcoming {
            let overlapping = busyWindows.contains { busy in
                let owned = plan.calendarEventId != nil && busy.id == plan.calendarEventId
                return !owned && !busy.isAllDay && busy.startDate < plan.endDate && busy.endDate > plan
                    .startDate
            }
            if overlapping {
                return ProactiveClewSignal(
                    id: "conflict-\(plan.id.uuidString)",
                    kind: .calendarConflict,
                    title: "Calendar conflict detected",
                    detail: "A meeting overlaps your planned \(plan.activityKind.rawValue) block.",
                    prompt: "Check my calendar conflicts and reschedule my overlapping workout.",
                    priority: 100
                )
            }
        }
        return nil
    }

    private static func detectRecoverySignal(
        snapshots: [DailyHealthSnapshot],
        now: Date
    ) -> ProactiveClewSignal? {
        guard let latest = snapshots.max(by: { $0.day < $1.day }), Calendar.current.isDate(
            latest.day,
            inSameDayAs: now
        ) else { return nil }
        let lowSleep = (latest.sleep?.durationHours ?? 8) < 6.0
        let highStress = (latest.mood?.stressScore ?? 1) >= 4
        guard lowSleep || highStress else { return nil }
        let reason = lowSleep ? "Sleep dipped under 6h." : "Stress is elevated today."
        return ProactiveClewSignal(
            id: "recovery-\(latest.id)",
            kind: .recoveryAdjustment,
            title: "Recovery check-in",
            detail: reason,
            prompt: "Review my sleep and stress today and adjust my training load or schedule if needed.",
            priority: 85
        )
    }
}
