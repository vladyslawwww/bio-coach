import Foundation
import SpindleDomain

extension PillarCalendarEngine {
    /// Mind is a weekly goal like strength. Checking in is what counts. How someone feels never raises or
    /// lowers it.
    static func evaluateMind(
        day: Date, dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        let checkIns = index.weeklyCheckInDays(containing: day)
        let target = max(1, thresholds.weeklyCheckInTarget)
        let week = "\(checkIns) of \(target) this week"
        func detail(_ status: PillarGoalStatus, _ reading: String, _ progress: Double) -> PillarDayDetail {
            PillarDayDetail(
                pillar: .mind,
                status: status,
                goalSummary: goalLabel(for: .mind, thresholds: thresholds),
                actualSummary: reading,
                progress: progress,
                parts: index.isTracked(index.checkInDays, on: day)
                    ? [PillarPart(title: "Check-ins", reading: week, progress: progress)] : []
            )
        }
        if let mood = index.snapshotsByDayID[dayID]?.mood {
            return detail(.met, "Mood \(mood.moodScore), energy \(mood.energyScore) of 5", 1)
        }
        if checkIns >= target {
            return detail(.protected, "Enough for the week, \(week)", 1)
        }
        return detail(.open, "No check-in, \(week)", Double(checkIns) / Double(target))
    }
}
