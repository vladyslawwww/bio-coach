import Foundation
public import SpindleDomain

/// What someone really did in the last four weeks, so a goal can be set next to it.
public struct GoalBaseline: Equatable, Sendable {
    static let weeks = 4

    public let averageSteps: Int?
    /// How many days that average is made of.
    let stepDays: Int
    public let averageSleepHours: Double?
    /// Sessions in each of the last four whole weeks.
    public let trainingDays: [Int]
    public let checkInDays: [Int]

    public init(input: HistoricalAnalytics3DEngine.Input) {
        let calendar = input.calendar
        let index = PillarCalendarDataIndex(input: input)
        let today = calendar.startOfDay(for: input.referenceDate)
        let recent = (1 ... Self.weeks * 7).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).flatMap {
                index.snapshotsByDayID[DailyHealthSnapshot.dayIdentifier(for: $0, calendar: calendar)]
            }
        }
        let steps = recent.compactMap(\.measuredSteps)
        stepDays = steps.count
        averageSteps = steps.isEmpty ? nil : steps.reduce(0, +) / steps.count
        averageSleepHours = BodyWeightReview.average(
            recent.compactMap(\.sleep?.durationHours).filter { $0.isFinite && $0 > 0 }
        )
        let ends = (1 ... Self.weeks).compactMap { offset -> Date? in
            guard let week = calendar.dateInterval(of: .weekOfYear, for: today) else { return nil }
            return calendar.date(byAdding: .day, value: -7 * (offset - 1) - 1, to: week.start)
        }
        trainingDays = ends.map {
            index.weeklyTrainingDays(
                containing: $0, minimumSets: PillarGoalThresholds.minimumStrengthWorkingSets
            )
        }
        checkInDays = ends.map { index.weeklyCheckInDays(containing: $0) }
    }

    /// How a goal compares with the last four weeks, in one or two short sentences.
    public func advice(for pillar: PillarKind, goal: PillarGoalThresholds) -> String {
        switch pillar {
        case .food: "Worked out from the result you want."
        case .movement: stepAdvice(goal.dailyStepGoal)
        case .strength: weekAdvice(trainingDays, goal: goal.weeklyWorkoutTarget, start: 2)
        case .mind: weekAdvice(checkInDays, goal: goal.weeklyCheckInTarget, start: 3)
        case .sleep: sleepAdvice(goal.sleepHoursGoal)
        }
    }

    /// A little more than now, in round numbers.
    static func closerSteps(from average: Int) -> Int {
        max(1000, Int((Double(average) * 1.15 / 500).rounded(.up)) * 500)
    }

    private func stepAdvice(_ goal: Int) -> String {
        guard let average = averageSteps else {
            return "Most of the benefit is in by 7,000. Your average shows up once steps are connected."
        }
        let now = "Your average is \(average.formatted())."
        if average >= goal {
            return "\(now) You already do this."
        }
        if Double(goal) <= Double(average) * 1.25 {
            return "\(now) This is a little more."
        }
        let closer = Self.closerSteps(from: average)
        return closer < goal
            ? "\(now) \(closer.formatted()) is an easier next step."
            : "\(now) This is a step up."
    }

    private func weekAdvice(_ weeks: [Int], goal: Int, start: Int) -> String {
        let best = weeks.max() ?? 0
        guard best > 0 else { return "Nothing in the last \(Self.weeks) weeks. \(start) is a good start." }
        let met = weeks.count { $0 >= goal }
        if met == Self.weeks {
            return "You did this in each of the last \(Self.weeks) weeks."
        }
        return met > 0
            ? "You did this in \(met) of the last \(Self.weeks) weeks."
            : "Your best of the last \(Self.weeks) weeks was \(best)."
    }

    private func sleepAdvice(_ goal: Double) -> String {
        guard let average = averageSleepHours else { return "Most adults need 7 hours or more." }
        let now = "You average \(SpindleDuration.text(hours: average))."
        if goal < 7 {
            return "\(now) Most adults need 7 hours or more."
        }
        return average >= goal
            ? "\(now) You already do this."
            : "\(now) That is \(SpindleDuration.text(hours: goal - average)) more."
    }
}
