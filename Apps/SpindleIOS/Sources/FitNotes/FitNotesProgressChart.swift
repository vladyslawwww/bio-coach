import Charts
import SpindleAnalytics
import SwiftUI

/// Exercise history with its takeaway in words, a selectable session and an audio graph.
struct FitNotesProgressChart: View {
    let exerciseName: String
    let records: [ExerciseSessionRecord]
    let metric: FitNotesGraphMetric
    let selectedRecord: ExerciseSessionRecord?
    @Binding var selectedDate: Date?

    var body: some View {
        if let takeaway {
            Text(takeaway).font(.subheadline.weight(.medium))
        }
        Chart {
            if let selectedRecord {
                RuleMark(x: .value("Selected session", selectedRecord.date))
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(records) { record in
                let yVal = metricValue(for: record)
                AreaMark(
                    x: .value("Date", record.date),
                    y: .value(metric.rawValue, yVal)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            SpindlePalette.strength.opacity(0.28),
                            SpindlePalette.strength.opacity(0.02),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                LineMark(
                    x: .value("Date", record.date),
                    y: .value(metric.rawValue, yVal)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(SpindlePalette.strength)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                PointMark(
                    x: .value("Date", record.date),
                    y: .value(metric.rawValue, yVal)
                )
                .foregroundStyle(SpindlePalette.strength)
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 200)
        .accessibilityChartDescriptor(chartDescriptor)
    }

    private var takeaway: String? {
        // Each set is saved as it is logged, so today's session may still grow.
        let past = records.filter { !Calendar.current.isDateInToday($0.date) }
        return past.isEmpty
            ? ChartTakeaway.sentence(values: records.map(metricValue), unit: "kg", noun: "session")
            : ChartTakeaway.sentence(values: past.map(metricValue), unit: "kg", noun: "past session")
    }

    private var chartDescriptor: SpindleChartDescriptor {
        SpindleChartDescriptor(
            title: "\(metric.rawValue), \(exerciseName)",
            summary: takeaway,
            horizontalTitle: "Session date",
            verticalTitle: "\(metric.rawValue) in kilograms",
            points: records.map { .init(date: $0.date, value: metricValue(for: $0)) },
            formatValue: { "\($0.formatted(.number.precision(.fractionLength(0 ... 2)))) kg" }
        )
    }

    private func metricValue(for record: ExerciseSessionRecord) -> Double {
        switch metric {
        case .estimated1RM: record.bestEstimated1RMKg
        case .maxWeight: record.bestWeightKg
        case .volume: record.totalVolumeKg
        }
    }
}
