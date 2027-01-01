public import Foundation
public import SpindleDomain

/// Pure deterministic engine surfacing calendar conflicts, plateaus, and recovery nudges for Coach.
public enum ProactiveCoachEngine {
    public static func signals(
        sessions: [WorkoutSession],
        snapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        busyWindows: [CalendarBusyWindow],
        patterns: [CorrelationFinding] = [],
        now: Date
    ) -> [ProactiveCoachSignal] {
        var found: [ProactiveCoachSignal] = []
        if let conflict = detectCalendarConflict(plans: plans, busyWindows: busyWindows, now: now) {
            found.append(conflict)
        }
        if let recovery = detectRecoverySignal(snapshots: snapshots, now: now) {
            found.append(recovery)
        }
        let report = analyzeProgress(sessions: sessions, now: now)
        if let stalled = report.stalledExercises.first {
            found.append(ProactiveCoachSignal(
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
            found.append(ProactiveCoachSignal(
                id: "plan-week",
                kind: .weekPlanning,
                title: "No sessions scheduled",
                detail: "Let Coach plan your week around your calendar.",
                prompt: "Check my calendar and schedule workouts this week matching my training style.",
                priority: 50
            ))
        }
        if let pattern = patterns.first {
            found.append(ProactiveCoachSignal(
                id: "pattern-\(pattern.id)",
                kind: .pattern,
                title: pattern.triggerSummary,
                detail: "\(pattern.outcomeSummary) over \(pattern.sampleSize) days.",
                prompt: "Look at my recovery patterns and suggest one small change for this week.",
                priority: 60
            ))
        }
        return found.sorted { $0.priority > $1.priority }
    }

    public static func analyzeProgress(
        sessions: [WorkoutSession],
        now: Date
    ) -> TrainingProgressReport {
        let eligible = sessions.filter { $0.startedAt <= now }
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)
        let fourteenDaysAgo = now.addingTimeInterval(-14 * 86400)
        let recent14 = eligible.filter { $0.startedAt >= fourteenDaysAgo && !$0.sets.isEmpty }
        let recent7 = eligible.filter { $0.startedAt >= sevenDaysAgo }
        let working7 = recent7.flatMap(\.sets).filter { !$0.isWarmup }

        var byMuscle: [String: Int] = [:]
        for set in working7 {
            let muscle = set.muscleGroup ?? ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle
            let label = muscle?.displayName ?? "Other"
            byMuscle[label, default: 0] += 1
        }

        let uniqueNames = Array(Set(eligible.flatMap(\.sets).map(\.exerciseName))).sorted()
        var progressing: [String] = []
        var stalled: [String] = []
        for name in uniqueNames {
            let records = ExerciseProgressAnalytics.history(forExerciseName: name, in: eligible)
            guard records.count >= 3 else { continue }
            let last3 = records.suffix(3).map(\.bestEstimated1RMKg)
            if last3[2] > last3[0] + 0.5 {
                progressing.append(name)
            } else if last3[2] <= last3[0] + 0.1, last3[1] <= last3[0] + 0.1 {
                stalled.append(name)
            }
        }

        return TrainingProgressReport(
            sessionsLast14Days: recent14.count,
            workingSetsLast7Days: working7.count,
            setsByMuscleLast7Days: byMuscle,
            progressingExercises: progressing,
            stalledExercises: stalled
        )
    }

    private static func detectCalendarConflict(
        plans: [PlannedActivityBlock],
        busyWindows: [CalendarBusyWindow],
        now: Date
    ) -> ProactiveCoachSignal? {
        let upcoming = plans.filter { $0.endDate > now }.sorted { $0.startDate < $1.startDate }
        for plan in upcoming {
            let overlapping = busyWindows.contains { busy in
                let owned = plan.calendarEventId != nil && busy.id == plan.calendarEventId
                return !owned && !busy.isAllDay && busy.startDate < plan.endDate && busy.endDate > plan
                    .startDate
            }
            if overlapping {
                return ProactiveCoachSignal(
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
    ) -> ProactiveCoachSignal? {
        guard let latest = snapshots.max(by: { $0.day < $1.day }), Calendar.current.isDate(
            latest.day,
            inSameDayAs: now
        ) else { return nil }
        let lowSleep = (latest.sleep?.durationHours ?? 8) < 6.0
        let highStress = (latest.mood?.stressScore ?? 1) >= 4
        guard lowSleep || highStress else { return nil }
        let reason = lowSleep ? "Sleep dipped under 6h." : "Stress is elevated today."
        return ProactiveCoachSignal(
            id: "recovery-\(latest.id)",
            kind: .recoveryAdjustment,
            title: "Recovery check-in",
            detail: reason,
            prompt: "Review my sleep and stress today and adjust my training load or schedule if needed.",
            priority: 85
        )
    }
}
