import BioCoachDomain
import Foundation

extension PillarCalendarEngine {
    static func evaluatePhysique(
        dayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        let goal = goalLabel(for: .physique, thresholds: thresholds)
        let nutrition = index.snapshotsByDayID[dayID]?.nutrition
        let hasBody = index.bodyDays.contains(dayID)
        if let nutrition, nutrition.proteinGrams > 0 {
            let targetProtein = max(1, nutrition.targetProteinGrams)
            let ratio = nutrition.proteinGrams / targetProtein
            let grams = Int(nutrition.proteinGrams.rounded())
            let target = Int(targetProtein.rounded())
            let status: PillarGoalStatus = ratio >= thresholds.proteinTargetRatio
                ? .met
                : (ratio >= 0.5 ? .partial : .open)
            let suffix = hasBody ? " · Weigh-in" : ""
            return PillarDayDetail(
                pillar: .physique,
                status: status,
                goalSummary: goal,
                actualSummary: "\(grams)g / \(target)g protein\(suffix)",
                progress: min(1, ratio / max(0.01, thresholds.proteinTargetRatio))
            )
        }
        return PillarDayDetail(
            pillar: .physique,
            status: hasBody ? .partial : .open,
            goalSummary: goal,
            actualSummary: hasBody ? "Body check-in logged" : "No nutrition or weigh-in",
            progress: hasBody ? 0.5 : 0
        )
    }

    static func evaluateLongevity(
        dayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        let snap = index.snapshotsByDayID[dayID]
        let steps = snap?.measuredSteps ?? 0
        let sleepHours = snap?.sleep?.durationHours
        let goal = sleepHours == nil
            ? "\(thresholds.dailyStepGoal) steps"
            : goalLabel(for: .longevity, thresholds: thresholds)
        let stepRatio = Double(steps) / Double(max(1, thresholds.dailyStepGoal))
        let sleepRatio = sleepHours.map { $0 / max(1, thresholds.sleepHoursGoal) } ?? 0
        let waterRatio = index.hydrationRatio(for: dayID)

        let stepsMet = stepRatio >= 1.0
        let sleepMet = sleepRatio >= 1.0
        let isMet = (stepsMet && (sleepHours == nil || sleepMet)) || (sleepMet && stepRatio >= 0.75)
        let isPartial = stepRatio >= 0.5 || sleepRatio >= 0.8 || waterRatio >= thresholds.hydrationTargetRatio
        let status: PillarGoalStatus = isMet ? .met : (isPartial ? .partial : .open)
        let progress = sleepHours == nil
            ? min(1, stepRatio)
            : min(1, (min(1, stepRatio) + min(1, sleepRatio)) / 2)
        return PillarDayDetail(
            pillar: .longevity,
            status: status,
            goalSummary: goal,
            actualSummary: longevitySummary(steps: steps, sleepHours: sleepHours, waterRatio: waterRatio),
            progress: progress
        )
    }

    private static func longevitySummary(steps: Int, sleepHours: Double?, waterRatio: Double) -> String {
        var parts: [String] = []
        if steps > 0 {
            parts.append("\(steps) steps")
        }
        if let sleepHours {
            parts.append(String(format: "%.1fh sleep", sleepHours))
        }
        if parts.isEmpty, waterRatio > 0 {
            parts.append("\(Int((waterRatio * 100).rounded()))% water")
        }
        return parts.isEmpty ? "No steps or sleep" : parts.joined(separator: " · ")
    }

    static func evaluateStrength(
        day: Date,
        dayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        let goal = goalLabel(for: .strength, thresholds: thresholds)
        let sets = index.workingSetsByDayID[dayID, default: 0]
        let required = max(1, thresholds.minimumStrengthWorkingSets)
        if sets >= required {
            let suffix = sets == 1 ? "set" : "sets"
            return PillarDayDetail(
                pillar: .strength,
                status: .met,
                goalSummary: goal,
                actualSummary: "\(sets) working \(suffix)",
                progress: 1.0
            )
        }
        let weeklyCount = index.weeklyTrainingDays(containing: day)
        if weeklyCount >= thresholds.weeklyWorkoutTarget {
            return PillarDayDetail(
                pillar: .strength,
                status: .protected,
                goalSummary: goal,
                actualSummary: "Rest day · \(weeklyCount)/\(thresholds.weeklyWorkoutTarget) this week",
                progress: 1.0
            )
        }
        return PillarDayDetail(
            pillar: .strength,
            status: .open,
            goalSummary: goal,
            actualSummary: sets > 0 ? "\(sets) / \(required) sets" : "No workout logged",
            progress: Double(sets) / Double(required)
        )
    }
}
