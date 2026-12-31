public import BioCoachDomain
public import Foundation

public struct BodyWeightReview: Equatable, Sendable {
    public struct Period: Identifiable, Equatable, Sendable {
        public let start: Date
        public let averageWeightKg: Double?
        public let weighInDays: Int
        public let averageIntakeKcal: Double?
        public let intakeDays: Int
        public let averageProteinGrams: Double?
        public let averageCarbohydratesGrams: Double?
        public let averageFatGrams: Double?
        public let changeKg: Double?

        public var id: Date {
            start
        }
    }

    public let weeks: [Period]
    public let months: [Period]
    public struct Expenditure: Equatable, Sendable {
        public let estimateKcal: Double
        public let approximate95PercentIntervalKcal: ClosedRange<Double>
        public let intakeDays: Int
        public let weighInDays: Int
    }

    public let expenditure: Expenditure?
    public var estimatedExpenditureKcal: Double? {
        expenditure?.estimateKcal
    }

    public static func build(
        measurements: MeasurementCheckInSnapshot,
        nutrition: [DailyHealthSnapshot],
        referenceDate: Date,
        calendar: Calendar
    ) -> Self {
        let days = reviewDays(
            measurements: measurements,
            nutrition: nutrition,
            through: referenceDate,
            calendar: calendar
        )
        return Self(
            weeks: summarize(days, by: .weekOfYear, calendar: calendar),
            months: summarize(days, by: .month, calendar: calendar),
            expenditure: observedExpenditure(
                days,
                referenceDate: referenceDate,
                calendar: calendar
            )
        )
    }

    struct Day {
        var weight: Double?
        var nutrition: DailyNutrition?

        var calories: Int? {
            guard
                let nutrition, nutrition.reportedFields.contains(.calories),
                nutrition.caloriesKcal > 0
            else {
                return nil
            }
            return nutrition.caloriesKcal
        }
    }

    private static func reviewDays(
        measurements: MeasurementCheckInSnapshot,
        nutrition: [DailyHealthSnapshot],
        through referenceDate: Date,
        calendar: Calendar
    ) -> [Date: Day] {
        let weighIns = measurements.dailyWeighIns(through: referenceDate, calendar: calendar)
        var result = Dictionary(uniqueKeysWithValues: weighIns.map {
            (calendar.startOfDay(for: $0.recordedAt), Day(weight: $0.value))
        })
        let today = calendar.startOfDay(for: referenceDate)
        for snapshot in nutrition where snapshot.day < today {
            let day = calendar.startOfDay(for: snapshot.day)
            if let record = snapshot.nutrition, record.isPartialDay != true {
                result[day, default: Day()].nutrition = record
            }
        }
        return result
    }

    private static func summarize(
        _ days: [Date: Day],
        by component: Calendar.Component,
        calendar: Calendar
    ) -> [Period] {
        let grouped = Dictionary(grouping: days.keys.sorted()) { date in
            calendar.dateInterval(of: component, for: date)?.start ?? date
        }
        let ordered = grouped.keys.sorted()
        var previous: Period?
        return ordered.map { start in
            let values = (grouped[start] ?? []).compactMap { days[$0] }
            let weights = values.compactMap(\.weight)
            let nutrition = values.compactMap(\.nutrition)
            let calories = values.compactMap(\.calories).map(Double.init)
            let weight = average(weights)
            let adjacent = calendar.date(byAdding: component, value: -1, to: start) == previous?.start
            let change = adjacent && weights.count >= 2 && (previous?.weighInDays ?? 0) >= 2
                ? weight.flatMap { value in previous?.averageWeightKg.map { value - $0 } }
                : nil
            let period = Period(
                start: start,
                averageWeightKg: weight,
                weighInDays: weights.count,
                averageIntakeKcal: average(calories),
                intakeDays: calories.count,
                averageProteinGrams: averageMacro(nutrition, field: .protein, value: \.proteinGrams),
                averageCarbohydratesGrams: averageMacro(
                    nutrition,
                    field: .carbohydrates,
                    value: \.carbsGrams
                ),
                averageFatGrams: averageMacro(nutrition, field: .fat, value: \.fatGrams),
                changeKg: change
            )
            previous = period
            return period
        }
    }

    private static func averageMacro(
        _ nutrition: [DailyNutrition],
        field: NutritionField,
        value: KeyPath<DailyNutrition, Double>
    ) -> Double? {
        average(nutrition.filter { $0.reportedFields.contains(field) }.map { $0[keyPath: value] })
    }

    static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
