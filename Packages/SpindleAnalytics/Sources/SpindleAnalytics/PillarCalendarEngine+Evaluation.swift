import Foundation
import SpindleDomain

/// What fills each pillar. Every part belongs to one pillar, parts of a pillar count the same, and a part
/// that is not tracked is left out instead of guessed.
extension PillarCalendarEngine {
    static func evaluate(
        _ pillar: PillarKind,
        day: Date,
        dayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> PillarDayDetail {
        if pillar == .strength {
            return evaluateStrength(day: day, dayID: dayID, index: index, thresholds: thresholds)
        }
        let parts = switch pillar {
        case .food: foodParts(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .movement: stepParts(dayID: dayID, index: index, thresholds: thresholds)
        case .mind: checkInParts(day: day, dayID: dayID, index: index)
        case .sleep: sleepParts(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .strength: [PillarPart]()
        }
        let progress = parts.isEmpty ? 0 : parts.reduce(0) { $0 + $1.progress } / Double(parts.count)
        let isMet = !parts.isEmpty && parts.allSatisfy(\.isMet)
        return PillarDayDetail(
            pillar: pillar,
            status: isMet ? .met : (progress >= 0.5 ? .partial : .open),
            goalSummary: goalLabel(for: pillar, thresholds: thresholds),
            actualSummary: (parts.first { !$0.isMet } ?? parts.first)?.reading ?? pillar.nothingYet,
            progress: progress,
            parts: parts
        )
    }

    private static func stepParts(
        dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> [PillarPart] {
        guard let steps = index.snapshotsByDayID[dayID]?.measuredSteps else { return [] }
        return [PillarPart(
            title: "Steps",
            reading: "\(steps.formatted()) steps",
            progress: Double(steps) / Double(max(1, thresholds.dailyStepGoal))
        )]
    }

    /// Checking in is what counts. How someone feels never raises or lowers it.
    private static func checkInParts(
        day: Date, dayID: String, index: PillarCalendarDataIndex
    ) -> [PillarPart] {
        if let mood = index.snapshotsByDayID[dayID]?.mood {
            return [PillarPart(
                title: "Check-in",
                reading: "Mood \(mood.moodScore), energy \(mood.energyScore) of 5",
                progress: 1
            )]
        }
        guard index.isTracked(index.checkInDays, on: day) else { return [] }
        return [PillarPart(title: "Check-in", reading: "No check-in yet", progress: 0)]
    }

    private static func sleepParts(
        day: Date, dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> [PillarPart] {
        guard
            let sleep = index.snapshotsByDayID[dayID]?.sleep,
            sleep.durationHours.isFinite, sleep.durationHours > 0
        else { return [] }
        var parts = [PillarPart(
            title: "Hours",
            reading: "\(sleep.durationHours.formatted(.number.precision(.fractionLength(1)))) h sleep",
            progress: sleep.durationHours / max(1, thresholds.sleepHoursGoal)
        )]
        if let hours = index.hoursFromUsualBedtime(on: day, dayID: dayID) {
            parts.append(PillarPart(
                title: "Regular bedtime",
                reading: hours < 0.25 ? "Bed at your usual time"
                    : "Bed \(SpindleDuration.text(hours: hours)) from your usual",
                progress: hours <= 1 ? 1 : 1 / hours
            ))
        }
        return parts
    }

    static func goalLabel(for pillar: PillarKind, thresholds: PillarGoalThresholds) -> String {
        switch pillar {
        case .food: "Protein, calories and water near your targets"
        case .movement: "\(thresholds.dailyStepGoal.formatted()) steps"
        case .strength: "Strength \(thresholds.weeklyWorkoutTarget) times a week"
        case .mind: "One check-in"
        case .sleep: "\(thresholds.sleepHoursGoal.formatted()) h, at a regular time"
        }
    }
}

private extension PillarKind {
    var nothingYet: String {
        switch self {
        case .food: "No food or water"
        case .movement: "No steps"
        case .strength: "No workout"
        case .mind: "No check-in"
        case .sleep: "No sleep data"
        }
    }
}
