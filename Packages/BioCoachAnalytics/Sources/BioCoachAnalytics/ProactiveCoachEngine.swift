public import BioCoachDomain
public import Foundation

/// Kind of proactive insight surfaced by the deterministic coaching signal engine.
public enum ProactiveSignalKind: String, Equatable, Sendable {
    case calendarConflict
    case recoveryAdjustment
    case progressPlateau
    case weekPlanning
}

/// A single actionable proactive nudge surfaced without spending API tokens until accepted.
public struct ProactiveCoachSignal: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: ProactiveSignalKind
    public let title: String
    public let detail: String
    public let prompt: String
    public let priority: Int

    public init(
        id: String,
        kind: ProactiveSignalKind,
        title: String,
        detail: String,
        prompt: String,
        priority: Int
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.prompt = prompt
        self.priority = priority
    }
}

/// Deterministic summary of recent lifting progression, plateaus, and weekly muscle volume.
public struct TrainingProgressReport: Equatable, Sendable {
    public let sessionsLast14Days: Int
    public let workingSetsLast7Days: Int
    public let setsByMuscleLast7Days: [String: Int]
    public let progressingExercises: [String]
    public let stalledExercises: [String]

    public init(
        sessionsLast14Days: Int,
        workingSetsLast7Days: Int,
        setsByMuscleLast7Days: [String: Int],
        progressingExercises: [String],
        stalledExercises: [String]
    ) {
        self.sessionsLast14Days = sessionsLast14Days
        self.workingSetsLast7Days = workingSetsLast7Days
        self.setsByMuscleLast7Days = setsByMuscleLast7Days
        self.progressingExercises = progressingExercises
        self.stalledExercises = stalledExercises
    }
}

/// Pure deterministic engine surfacing calendar conflicts, plateaus, and recovery nudges for Coach.
public enum ProactiveCoachEngine {
    public static func signals(
        sessions: [WorkoutSession],
        snapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        busyWindows: [CalendarBusyWindow],
        now: Date
    ) -> [ProactiveCoachSignal] {
        var found: [ProactiveCoachSignal] = []
        if let conflict = detectCalendarConflict(plans: plans, busyWindows: busyWindows, now: now) {
            found.append(conflict)
        }
        if let recovery = detectRecoverySignal(snapshots: snapshots) {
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
        return found.sorted { $0.priority > $1.priority }
    }

    public static func analyzeProgress(
        sessions: [WorkoutSession],
        now: Date
    ) -> TrainingProgressReport {
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)
        let fourteenDaysAgo = now.addingTimeInterval(-14 * 86400)
        let recent14 = sessions.filter { $0.startedAt >= fourteenDaysAgo && !$0.sets.isEmpty }
        let recent7 = sessions.filter { $0.startedAt >= sevenDaysAgo }
        let working7 = recent7.flatMap(\.sets).filter { !$0.isWarmup }

        var byMuscle: [String: Int] = [:]
        for set in working7 {
            let muscle = set.muscleGroup ?? ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle
            let label = muscle?.displayName ?? "Other"
            byMuscle[label, default: 0] += 1
        }

        let uniqueNames = Array(Set(sessions.flatMap(\.sets).map(\.exerciseName))).sorted()
        var progressing: [String] = []
        var stalled: [String] = []
        for name in uniqueNames {
            let records = ExerciseProgressAnalytics.history(forExerciseName: name, in: sessions)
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
        snapshots: [DailyHealthSnapshot]
    ) -> ProactiveCoachSignal? {
        guard let latest = snapshots.last else { return nil }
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
