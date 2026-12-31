import BioCoachDomain
import Foundation

extension PillarCalendarEngine {
    static func evaluateConsistency(habits: [String: Bool]) -> PillarDayDetail {
        let goal = "2 or more habits logged"
        let hitCount = habits.values.count { $0 }
        let status: PillarGoalStatus = hitCount >= 2 ? .met : (hitCount == 1 ? .partial : .open)
        let summary = hitCount == 0
            ? "No habits logged"
            : "\(hitCount) habit\(hitCount == 1 ? "" : "s") logged"
        return PillarDayDetail(
            pillar: .consistency,
            status: status,
            goalSummary: goal,
            actualSummary: summary,
            progress: min(1, Double(hitCount) / 2.0)
        )
    }

    static func evaluateReadiness(dayID: String, index: PillarCalendarDataIndex) -> PillarDayDetail {
        let goal = "Mood and energy check-in"
        let snap = index.snapshotsByDayID[dayID]
        if let mood = snap?.mood {
            return PillarDayDetail(
                pillar: .readiness,
                status: .met,
                goalSummary: goal,
                actualSummary: "Mood \(mood.moodScore), energy \(mood.energyScore) of 5",
                progress: 1.0
            )
        }
        let hasRecovery = snap?.sleep != nil || snap?.hrvMilliseconds != nil || snap?
            .restingHeartRateBpm != nil
        return PillarDayDetail(
            pillar: .readiness,
            status: hasRecovery ? .partial : .open,
            goalSummary: goal,
            actualSummary: hasRecovery ? "Recovery metrics synced" : "No check-in logged",
            progress: hasRecovery ? 0.5 : 0
        )
    }

    static func applyProtection(
        detail: PillarDayDetail,
        priorStatus: PillarGoalStatus?,
        context: PillarProtectionContext
    ) -> PillarDayDetail {
        guard detail.status == .open else { return detail }
        if context.isPaused {
            return protectedDetail(detail, actual: "Paused")
        }
        if detail.pillar == .strength, priorStatus == .met {
            let weeklyCount = context.index.weeklyTrainingDays(containing: context.day)
            let target = context.thresholds.weeklyWorkoutTarget
            return protectedDetail(detail, actual: "Recovery day · \(weeklyCount)/\(target) this week")
        }
        if !context.isToday, priorStatus == .met {
            return protectedDetail(detail, actual: "Rest day")
        }
        return detail
    }

    private static func protectedDetail(_ detail: PillarDayDetail, actual: String) -> PillarDayDetail {
        PillarDayDetail(
            pillar: detail.pillar,
            status: .protected,
            goalSummary: detail.goalSummary,
            actualSummary: actual,
            progress: 1.0
        )
    }

    static func habitMap(
        for dayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> [String: Bool] {
        let snap = index.snapshotsByDayID[dayID]
        return [
            "training": index.workingSetsByDayID[dayID, default: 0] > 0,
            "hydration": index.hydrationRatio(for: dayID) >= 0.5,
            "supplements": index.supplementDays.contains(dayID),
            "mood": snap?.mood != nil,
            "nutrition": snap?.nutrition?.reportedFields.contains(.calories) == true,
            "body": index.bodyDays.contains(dayID),
            "steps": (snap?.measuredSteps ?? 0) >= thresholds.dailyStepGoal / 2,
        ]
    }

    static func goalLabel(for pillar: PillarKind, thresholds: PillarGoalThresholds) -> String {
        switch pillar {
        case .physique:
            let pct = Int((thresholds.proteinTargetRatio * 100).rounded())
            return "Protein at \(pct)% of target or more"
        case .longevity:
            return String(
                format: "%d steps and %.1f h sleep",
                thresholds.dailyStepGoal,
                thresholds.sleepHoursGoal
            )
        case .strength:
            return "Strength \(thresholds.weeklyWorkoutTarget) times a week"
        case .consistency:
            return "2 or more habits logged"
        case .readiness:
            return "Mood and energy check-in"
        }
    }
}
