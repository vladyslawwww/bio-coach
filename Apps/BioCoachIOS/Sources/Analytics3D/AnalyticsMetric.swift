import BioCoachAnalytics
import BioCoachDomain
import Foundation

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
    /// Totals from this date on are still growing, so the takeaway leaves them out.
    let openSince: Date?
    var id: String {
        title
    }

    init(
        _ title: String,
        _ unit: String,
        _ samples: [Sample],
        direction: String = "◎ Target",
        noun: String = "reading",
        openSince: Date? = nil
    ) {
        self.title = title
        self.unit = unit
        self.samples = samples
        self.direction = direction
        self.noun = noun
        self.openSince = openSince
    }

    var average: Double {
        samples.reduce(0) { $0 + $1.value } / Double(max(1, samples.count))
    }

    var takeaway: String? {
        let finished = samples.filter { $0.date < (openSince ?? .distantFuture) }
        return ChartTakeaway.sentence(values: finished.map(\.value), unit: unit, noun: noun)
    }

    var chartDescriptor: BioChartDescriptor {
        BioChartDescriptor(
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
            let noun = report.range == .week ? "full day" : "full week"
            let open = HistoricalAnalytics3DEngine.openTrainingPeriodStart(
                range: report.range, referenceDate: input.referenceDate, calendar: input.calendar
            )
            return [
                Self("Volume", "kg", primary, noun: noun, openSince: open),
                Self("Working sets", "sets", secondary, noun: noun, openSince: open),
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
            return [Self("Weight & trend", "kg", weights), Self("Body fat", "%", fat)]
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
            Self(title, unit, samples, noun: "full day", openSince: today)
        }
        if report.lens == .nutrition {
            let calories = readings { $0.nutrition.map { Double($0.caloriesKcal) } }
            return [
                dayTotal("Calories", "kcal", calories),
                dayTotal("Protein", "g", secondary),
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
