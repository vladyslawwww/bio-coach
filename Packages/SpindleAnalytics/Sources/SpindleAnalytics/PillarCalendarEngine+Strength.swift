import Foundation
import SpindleDomain

extension PillarCalendarEngine {
    /// Strength is a weekly goal. A day is done once it holds a session, or the week has enough of them.
    static func evaluateStrength(
        day: Date, dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        let sets = index.workingSetsByDayID[dayID, default: 0]
        let required = max(1, thresholds.minimumStrengthWorkingSets)
        let trained = index.weeklyTrainingDays(containing: day, minimumSets: required)
        let target = max(1, thresholds.weeklyWorkoutTarget)
        let week = "\(trained) of \(target) this week"
        func detail(_ status: PillarGoalStatus, _ reading: String, _ progress: Double) -> PillarDayDetail {
            PillarDayDetail(
                pillar: .strength,
                status: status,
                goalSummary: goalLabel(for: .strength, thresholds: thresholds),
                actualSummary: reading,
                progress: progress,
                parts: index.isTracked(index.trainingDays, on: day)
                    ? [PillarPart(title: "Sessions", reading: week, progress: progress)] : []
            )
        }
        if sets >= required {
            return detail(.met, "\(sets) working \(sets == 1 ? "set" : "sets"), \(week)", 1)
        }
        if trained >= target {
            return detail(.protected, "Rest day, \(week)", 1)
        }
        if sets > 0 {
            return detail(.open, "\(sets) of \(required) sets", Double(sets) / Double(required))
        }
        return detail(.open, week, Double(trained) / Double(target))
    }
}
