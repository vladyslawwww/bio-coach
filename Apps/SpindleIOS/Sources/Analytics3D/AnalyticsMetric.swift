import Foundation
import SpindleAnalytics
import SpindleDomain

struct AnalyticsMetric: Identifiable {
    struct Sample: Identifiable {
        let id: String
        let date: Date
        let value: Double
        var trend: Double?
    }

    let title: String
    let unit: String
    let direction: String
    let samples: [Sample]
    /// What one sample is, in the singular.
    let noun: String
    /// When set, only totals that start in here are final. The takeaway and average leave out the rest.
    let wholePeriods: Range<Date>?
    var id: String {
        title
    }

    init(
        _ title: String,
        _ unit: String,
        _ samples: [Sample],
        direction: String = "◎ Target",
        noun: String = "reading",
        wholePeriods: Range<Date>? = nil
    ) {
        self.title = title
        self.unit = unit
        self.samples = samples
        self.direction = direction
        self.noun = noun
        self.wholePeriods = wholePeriods
    }

    private var comparable: [Sample] {
        guard let wholePeriods else { return samples }
        return samples.filter { wholePeriods.contains($0.date) }
    }

    /// Covers the same readings as the takeaway, so the two never disagree.
    var average: Double {
        let values = (comparable.isEmpty ? samples : comparable).map(\.value)
        return values.reduce(0, +) / Double(max(1, values.count))
    }

    var averageLabel: String {
        let scope = wholePeriods == nil || comparable.isEmpty ? "Period average" : "Average per \(noun)"
        return "\(scope) \(formatted(average))"
    }

    var takeaway: String? {
        ChartTakeaway.sentence(values: comparable.map(\.value), unit: unit, noun: noun)
    }

    var chartDescriptor: SpindleChartDescriptor {
        SpindleChartDescriptor(
            title: title,
            summary: takeaway,
            horizontalTitle: "Date",
            verticalTitle: title,
            points: samples.map { .init(date: $0.date, value: $0.value) },
            trend: samples.compactMap { sample in sample.trend.map { .init(date: sample.date, value: $0) } },
            formatValue: formatted
        )
    }

    func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 2))) + (unit == "%" ? "" : " ") + unit
    }

    static func series(
        report: HistoricalAnalyticsLensReport,
        input: HistoricalAnalytics3DEngine.Input
    ) -> [Self] {
        let points = report.trendSeries
        let primary = points.map { Sample(id: $0.id, date: $0.date, value: $0.primaryValue) }
        let secondary = points.compactMap { point in
            point.secondaryValue.map { Sample(id: point.id, date: point.date, value: $0) }
        }
        switch report.lens {
        case .training:
            // Rest days and weeks have no bar, so the average does not include them.
            let noun = report.range == .week ? "training day" : "training week"
            let whole = HistoricalAnalytics3DEngine.wholeTrainingPeriods(
                range: report.range, referenceDate: input.referenceDate, calendar: input.calendar
            )
            return [
                Self("Volume", "kg", primary, noun: noun, wholePeriods: whole),
                Self("Working sets", "sets", secondary, noun: noun, wholePeriods: whole),
            ]
        case .body:
            let weights = points.map {
                Sample(id: $0.id, date: $0.date, value: $0.primaryValue, trend: $0.secondaryValue)
            }
            let cutoff = report.range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
            let fat = input.measurements.selectedTrend(for: .bodyFatPercent)
                .filter { $0.recordedAt >= (cutoff ?? .distantPast) && $0.recordedAt <= input.referenceDate }
                .sorted { $0.recordedAt < $1.recordedAt }
                .map { Sample(id: $0.id.uuidString, date: $0.recordedAt, value: $0.value) }
            return [Self("Weight and trend", "kg", weights), Self("Body fat", "%", fat)]
        case .nutrition, .recovery:
            return dailySeries(report, input: input, primary: primary, secondary: secondary)
        }
    }

    private static func dailySeries(
        _ report: HistoricalAnalyticsLensReport,
        input: HistoricalAnalytics3DEngine.Input,
        primary: [Sample],
        secondary: [Sample]
    ) -> [Self] {
        let days = Dictionary(
            input.healthSnapshots.map { ($0.id, $0) },
            uniquingKeysWith: { _, last in last }
        )
        func readings(_ extract: (DailyHealthSnapshot) -> Double?) -> [Sample] {
            report.trendSeries.compactMap { point in
                guard let day = days[point.id], let value = extract(day) else { return nil }
                return Sample(id: point.id, date: point.date, value: value)
            }
        }
        let today = input.calendar.startOfDay(for: input.referenceDate)
        func dayTotal(_ title: String, _ unit: String, _ samples: [Sample]) -> Self {
            Self(title, unit, samples, noun: "full day", wholePeriods: .distantPast ..< today)
        }
        if report.lens == .nutrition {
            /// A day with only one of the two logged holds a zero for the other, which is not a reading.
            func reported(
                _ field: NutritionField,
                _ value: @escaping (DailyNutrition) -> Double
            ) -> [Sample] {
                readings { $0.nutrition.flatMap { $0.reportedFields.contains(field) ? value($0) : nil } }
            }
            return [
                dayTotal("Calories", "kcal", reported(.calories) { Double($0.caloriesKcal) }),
                dayTotal("Protein", "g", reported(.protein) { Double($0.proteinGrams) }),
                dayTotal("Hydration", "mL", primary.filter { $0.value > 0 }),
            ]
        }
        let higher = "↑ Higher is better"
        return [
            Self("Sleep", "h", readings { $0.sleep?.durationHours }),
            Self("HRV", "ms", readings { $0.heart?.hrvMilliseconds ?? $0.sleep?.hrvMilliseconds }),
            dayTotal("Steps", "steps", readings { $0.measuredSteps.map(Double.init) }),
            Self("Mood", "/5", readings { $0.mood.map { Double($0.moodScore) } }, direction: higher),
            Self("Energy", "/5", readings { $0.mood.map { Double($0.energyScore) } }, direction: higher),
            Self(
                "Stress",
                "/5",
                readings { $0.mood.map { Double($0.stressScore) } },
                direction: "↓ Lower is better"
            ),
        ]
    }
}
