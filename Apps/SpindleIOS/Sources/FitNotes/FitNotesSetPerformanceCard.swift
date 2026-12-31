import Charts
import SpindleAnalytics
import SpindleDomain
import SwiftUI

struct FitNotesSetPerformanceCard: View {
    private enum Metric: String, CaseIterable {
        case load = "Load"
        case reps = "Reps"
        case reserve = "In reserve"

        func value(for set: ExerciseSetLog) -> Double {
            switch self {
            case .load: set.loadKg
            case .reps: Double(set.reps)
            case .reserve: Double(set.rir)
            }
        }
    }

    let record: ExerciseSessionRecord
    @State private var metric: Metric = .reps
    @State private var selectedSet: Int?

    var body: some View {
        SpindleSurfaceCard {
            LabeledContent(
                "Set performance",
                value: record.date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
            )
            .font(.subheadline.weight(.semibold))
            Picker("Compare sets by", selection: $metric) {
                ForEach(Metric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Chart {
                ForEach(Array(record.sets.enumerated()), id: \.element.id) { index, set in
                    BarMark(
                        x: .value("Set", index + 1),
                        y: .value(metric.rawValue, metric.value(for: set)),
                        width: .ratio(0.65)
                    )
                    .foregroundStyle(set.isWarmup ? Color.secondary.opacity(0.45) : SpindlePalette.strength)
                    .opacity(selectedSet == nil || selectedSet == index + 1 ? 1 : 0.45)
                }
            }
            .chartXAxis { AxisMarks(values: Array(1 ... max(1, record.sets.count))) }
            .chartXSelection(value: $selectedSet)
            .frame(height: 128)
            .accessibilityChartDescriptor(chartDescriptor)
            let index = (selectedSet ?? record.sets.count) - 1
            if record.sets.indices.contains(index) {
                setDetails(record.sets[index], index: index + 1)
            }
        }
    }

    private var chartDescriptor: SpindleChartDescriptor {
        SpindleChartDescriptor(
            title: "\(metric.rawValue) by set",
            summary: nil,
            horizontalTitle: "Set",
            verticalTitle: metric.rawValue,
            points: record.sets.enumerated().map { index, set in
                .init(
                    position: Double(index + 1),
                    label: "Set \(index + 1)\(set.isWarmup ? ", warm-up" : "")",
                    value: metric.value(for: set)
                )
            },
            isContinuous: false,
            formatValue: { $0.formatted(.number.precision(.fractionLength(0 ... 2))) }
        )
    }

    private func setDetails(_ set: ExerciseSetLog, index: Int) -> some View {
        let load = set.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
        let estimated = set.estimatedOneRepMaxKg.formatted(.number.precision(.fractionLength(0 ... 1)))
        return VStack(alignment: .leading, spacing: 4) {
            Text("Set \(index) · \(set.isWarmup ? "Warm-up" : "Working")").font(.footnote.weight(.semibold))
            Text("\(load) kg × \(set.reps), \(set.rir) in reserve, one-rep max about \(estimated) kg")
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            Text("Connection \(set.mindMuscleConnection)/5 · Tension \(set.perceivedTension)/5")
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
    }
}
