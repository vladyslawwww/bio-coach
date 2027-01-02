public import Foundation
public import SpindleDomain

/// What a wanted result asks for, and how far it may go. Fixed rules, so the answer is the same without AI or
/// a connection.
public struct GoalPlan: Equatable, Sendable {
    public enum Limit: Equatable, Sendable {
        /// Losing more than 1% of body weight a week tends to cost muscle.
        case muscle
        /// Gaining more than 0.5% a week mostly adds fat.
        case fatGain
        /// Food would have to go under the daily minimum.
        case food
        /// The weight is already at the low end for the height.
        case underweight
    }

    /// The body as the last readings show it.
    public struct Body: Equatable, Sendable {
        public let weightKg: Double
        public let waistCm: Double?
        public let heightCm: Double?
        /// What the logs show this body uses in a day.
        public let measuredKcal: Double?

        public init(weightKg: Double, waistCm: Double?, heightCm: Double?, measuredKcal: Double?) {
            self.weightKg = weightKg
            self.waistCm = waistCm
            self.heightCm = heightCm
            self.measuredKcal = measuredKcal
        }

        /// Nil until there is a weight to work from.
        public init?(input: HistoricalAnalytics3DEngine.Input) {
            /// Averaged over the last week of readings, because one morning can be a kilogram off.
            func recent(_ kind: BodyMeasurementKind) -> Double? {
                let readings = input.measurements.selectedTrend(for: kind)
                    .filter { $0.recordedAt <= input.referenceDate && kind.accepts($0.value) }
                guard let last = readings.map(\.recordedAt).max() else { return nil }
                let week = readings.filter { last.timeIntervalSince($0.recordedAt) < 7 * 86400 }
                return BodyWeightReview.average(week.map(\.value)).map { ($0 * 10).rounded() / 10 }
            }
            guard let weight = recent(.weight) else { return nil }
            self.init(
                weightKg: weight,
                waistCm: recent(.waist),
                heightCm: recent(.height),
                measuredKcal: BodyWeightReview.build(
                    measurements: input.measurements,
                    nutrition: input.healthSnapshots,
                    referenceDate: input.referenceDate,
                    calendar: input.calendar
                ).estimatedExpenditureKcal
            )
        }

        public func value(_ measure: BodyGoal.Measure) -> Double? {
            switch measure {
            case .weight: weightKg
            case .waist: waistCm
            }
        }

        /// Per kilogram, the middle of the range used for adults who move a little.
        static let firstGuessKcalPerKg = 30.0

        public var maintenanceKcal: Double {
            measuredKcal ?? activeWeightKg * Self.firstGuessKcalPerKg
        }

        /// Body fat uses little energy and needs no protein, so this stops growing at a BMI of 30.
        var activeWeightKg: Double {
            heightCm.map { min(weightKg, 30 * pow($0 / 100, 2)) } ?? weightKg
        }
    }

    public static let paceStep = 0.05
    public static let minimumKcal = 1200.0
    public static let minimumBMI = 18.5
    /// One kilogram of body weight over a week, as kcal a day. A centimetre of waist is taken as a kilogram.
    static let kcalPerWeeklyKg = 1100.0

    /// The fastest pace on offer, and the rule that stops it there.
    public static func fastestPace(losing: Bool, body: Body) -> (pace: Double, limit: Limit) {
        func stepped(_ pace: Double) -> Double {
            (max(0, pace) / paceStep + 1e-9).rounded(.down) * paceStep
        }
        guard losing else { return (stepped(body.weightKg * 0.005), .fatGain) }
        if let lowest = lowestTarget(.weight, body: body), body.weightKg <= lowest {
            return (0, .underweight)
        }
        let muscle = body.weightKg * 0.01
        let food = (body.maintenanceKcal - minimumKcal) / kcalPerWeeklyKg
        return food < muscle ? (stepped(food), .food) : (stepped(muscle), .muscle)
    }

    /// The lowest weight a goal may aim for. Nil without a height, or for a waist.
    public static func lowestTarget(_ measure: BodyGoal.Measure, body: Body) -> Double? {
        guard measure == .weight, let height = body.heightCm else { return nil }
        return (minimumBMI * pow(height / 100, 2) * 2).rounded(.up) / 2
    }

    /// Every target that makes sense for an adult, from the lowest healthy one where that is known.
    public static func targetRange(_ measure: BodyGoal.Measure, body: Body) -> ClosedRange<Double> {
        switch measure {
        case .weight: (lowestTarget(.weight, body: body) ?? 30) ... 300
        case .waist: 50 ... 200
        }
    }

    /// Whether the goal keeps to every limit.
    public static func allows(_ goal: BodyGoal, body: Body) -> Bool {
        let losing = goal.changePerWeek < 0
        let range = targetRange(goal.measure, body: body)
        if goal.pacePerWeek == 0 {
            return true
        }
        guard losing ? goal.target >= range.lowerBound : goal.target <= range.upperBound
        else { return false }
        // mutant-equivalent: the 1e-9 is slack for rounding, so no pace lands exactly on the limit.
        return goal.pacePerWeek <= fastestPace(losing: losing, body: body).pace + 1e-9
    }

    /// Calories and protein a day that fit the goal and the body as it is now. Without a goal, or once it is
    /// reached, they hold the weight.
    public static func food(for goal: BodyGoal?, body: Body) -> NutritionDailyTarget {
        var change = goal?.changePerWeek ?? 0
        if let goal, let current = body.value(goal.measure), goal.hasArrived(at: current) {
            change = 0
        }
        let pace = min(abs(change), fastestPace(losing: change < 0, body: body).pace)
        change = change < 0 ? -pace : pace
        let kcal = max(minimumKcal, body.maintenanceKcal + change * kcalPerWeeklyKg)
        let weight = body.activeWeightKg
        let perKg = change < 0 ? 1.8 : 1.6
        return NutritionDailyTarget(
            caloriesKcal: Int((kcal / 50).rounded()) * 50,
            proteinGrams: (weight * perKg / 5).rounded() * 5
        )
    }

    /// When the target is likely, from a little faster to a good deal slower than planned. Nil when there is
    /// nothing left to reach.
    public static func expectedDates(
        for goal: BodyGoal, from current: Double, now: Date, calendar: Calendar
    ) -> ClosedRange<Date>? {
        let left = goal.changePerWeek < 0 ? current - goal.target : goal.target - current
        guard goal.pacePerWeek > 0, left > 0 else { return nil }
        let days = left / goal.pacePerWeek * 7
        let today = calendar.startOfDay(for: now)
        guard
            let first = calendar.date(byAdding: .day, value: Int((days * 0.9).rounded()), to: today),
            let last = calendar.date(byAdding: .day, value: Int((days * 1.3).rounded(.up)), to: today)
        else { return nil }
        return first ... last
    }
}
