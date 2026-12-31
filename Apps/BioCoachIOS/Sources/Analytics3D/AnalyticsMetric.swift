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
    var id: String {
        title
    }

    init(_ title: String, _ unit: String, _ samples: [Sample], direction: String = "◎ Target") {
        self.title = title
        self.unit = unit
        self.samples = samples
        self.direction = direction
    }

    var average: Double {
        samples.reduce(0) { $0 + $1.value } / Double(max(1, samples.count))
    }

    var takeaway: String? {
        ChartTakeaway.sentence(values: samples.map(\.value), unit: unit, noun: "reading")
    }

    var chartDescriptor: BioChartDescriptor {
        BioChartDescriptor(
            title: title,
            summary: takeaway,
            horizontalTitle: "Date",
            verticalTitle: title,
            points: samples.map { .init(date: $0.date, value: $0.value) },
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
            return [Self("Volume", "kg", primary), Self("Working sets", "sets", secondary)]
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
        if report.lens == .nutrition {
            let calories = readings { $0.nutrition.map { Double($0.caloriesKcal) } }
            return [
                Self("Calories", "kcal", calories),
                Self("Protein", "g", secondary),
                Self("Hydration", "mL", primary.filter { $0.value > 0 }),
            ]
        }
        let higher = "↑ Higher is better"
        return [
            Self("Sleep", "h", readings { $0.sleep?.durationHours }),
            Self("HRV", "ms", readings { $0.heart?.hrvMilliseconds ?? $0.sleep?.hrvMilliseconds }),
            Self("Steps", "steps", readings { $0.measuredSteps.map(Double.init) }),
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
