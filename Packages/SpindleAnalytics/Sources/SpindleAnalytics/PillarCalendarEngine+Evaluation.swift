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

    private static func foodParts(
        day: Date, dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> [PillarPart] {
        let nutrition = index.snapshotsByDayID[dayID]?.nutrition
        var parts: [PillarPart] = []
        if index.isTracked(index.proteinDays, on: day) {
            let grams = nutrition?.proteinGrams ?? 0
            let target = nutrition?.targetProteinGrams ?? 0
            parts.append(PillarPart(
                title: "Protein",
                reading: target > 0
                    ? "\(safeRoundedInt(grams)) of \(safeRoundedInt(target)) g protein" : "No food yet",
                progress: target > 0 ? grams / target / thresholds.proteinTargetRatio : 0
            ))
        }
        if index.isTracked(index.calorieDays, on: day) {
            let eaten = Double(nutrition?.caloriesKcal ?? 0)
            let target = Double(nutrition?.targetCaloriesKcal ?? 0)
            parts.append(PillarPart(
                title: "Calories",
                reading: target > 0
                    ? "\(Int(eaten).formatted()) of \(Int(target).formatted()) kcal" : "No food yet",
                progress: calorieProgress(eaten: eaten, target: target)
            ))
        }
        if index.isTracked(index.waterDays, on: day) {
            let logged = index.waterMlByDayID[dayID, default: 0]
            parts.append(PillarPart(
                title: "Water",
                reading: "\(logged.formatted()) of \(index.waterGoalMl.formatted()) mL water",
                progress: index.hydrationRatio(for: dayID) / thresholds.hydrationTargetRatio
            ))
        }
        return parts
    }

    /// Full within a tenth of the target on either side, because no day lands on the exact number.
    static func calorieProgress(eaten: Double, target: Double) -> Double {
        guard target > 0, eaten > 0 else { return 0 }
        let ratio = eaten / target
        return ratio > 1.1 ? 1.1 / ratio : ratio / 0.9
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

    /// Strength is a weekly goal. A day is done once it holds a session, or the week has enough of them.
    private static func evaluateStrength(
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

    private static func safeRoundedInt(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int(min(max(value, 0), 100_000).rounded())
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
