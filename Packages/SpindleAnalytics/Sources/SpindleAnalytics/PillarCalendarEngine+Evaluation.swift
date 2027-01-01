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
        switch pillar {
        case .strength:
            return evaluateStrength(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .mind:
            return evaluateMind(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .food, .movement, .sleep: break
        }
        let parts = switch pillar {
        case .food: foodParts(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .movement: movementParts(dayID: dayID, index: index, thresholds: thresholds)
        case .sleep: sleepParts(day: day, dayID: dayID, index: index, thresholds: thresholds)
        case .strength, .mind: [PillarPart]()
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

    /// Steps or cardio, whichever is further along. Running gives both, so they are never added up.
    private static func movementParts(
        dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> [PillarPart] {
        let steps = index.snapshotsByDayID[dayID]?.measuredSteps
        let minutes = index.cardioMinutesByDayID[dayID]
        guard steps != nil || minutes != nil else { return [] }
        let walked = Double(steps ?? 0) / Double(max(1, thresholds.dailyStepGoal))
        let trained = Double(minutes ?? 0) / Double(PillarGoalThresholds.dailyCardioMinutes)
        return [PillarPart(
            title: "Steps or cardio",
            reading: [steps.map { "\($0.formatted()) steps" }, minutes.map { "\($0) min cardio" }]
                .compactMap(\.self).joined(separator: ", "),
            progress: max(walked, trained)
        )]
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
        case .movement: "\(thresholds.dailyStepGoal.formatted()) steps, "
            + "or \(PillarGoalThresholds.dailyCardioMinutes) min of cardio"
        case .strength: "Strength \(thresholds.weeklyWorkoutTarget) times a week"
        case .mind: "Check in \(thresholds.weeklyCheckInTarget) times a week"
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
