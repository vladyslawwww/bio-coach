import Charts
import SpindleAnalytics
import SwiftUI

/// The last four weeks of one pillar. Drag across it to read a day.
struct SpindleStrandChart: View {
    let strand: PillarStrand
    let calendar: Calendar
    @State private var selectedDay: Date?

    private var selected: PillarStrand.Sample? {
        guard let selectedDay else { return strand.samples.last }
        return strand.samples.min {
            abs($0.day.timeIntervalSince(selectedDay)) < abs($1.day.timeIntervalSince(selectedDay))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(strand.measure).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                Spacer()
                if let selected {
                    Text(caption(for: selected), number: SpindlePillar(kind: strand.pillar).color)
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                }
            }
            Chart {
                ForEach(strand.samples) { sample in
                    BarMark(
                        x: .value("Day", sample.day, unit: .day, calendar: calendar),
                        y: .value(strand.measure, sample.value),
                        width: .ratio(0.62)
                    )
                    .cornerRadius(3)
                    .foregroundStyle(SpindlePillar(kind: strand.pillar).color)
                    .opacity(opacity(of: sample))
                }
                if let goal = strand.goal {
                    RuleMark(y: .value("Goal", goal))
                        .foregroundStyle(SpindlePalette.inkMuted)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
            }
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), collisionResolution: .greedy)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { mark in
                    // Every measure here counts whole things, so half steps on the axis would mean nothing.
                    if let value = mark.as(Double.self), value == value.rounded() {
                        AxisGridLine().foregroundStyle(SpindlePalette.strokeSubtle)
                        AxisValueLabel().foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
            }
            .frame(height: 220)
            .accessibilityChartDescriptor(descriptor)
            if let goal = strand.goal {
                Text("Dashed line: your goal, \(ChartTakeaway.reading(goal, unit: strand.unit))")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
        }
    }

    private func opacity(of sample: PillarStrand.Sample) -> Double {
        if selectedDay != nil {
            return sample == selected ? 1 : 0.4
        }
        return sample.isPartial ? 0.55 : 1
    }

    private func caption(for sample: PillarStrand.Sample) -> String {
        let value = ChartTakeaway.reading(sample.value, unit: strand.unit)
        if
            calendar.isDate(sample.day, inSameDayAs: strand.samples.last?.day ?? sample.day),
            sample.isPartial
        {
            return "\(value) so far today"
        }
        return "\(value), \(sample.day.formatted(.dateTime.weekday(.abbreviated).day()))"
    }

    private var descriptor: SpindleChartDescriptor {
        SpindleChartDescriptor(
            title: strand.pillar.title,
            summary: strand.takeaway,
            horizontalTitle: "Day",
            verticalTitle: strand.measure,
            points: strand.samples.map {
                .init(
                    position: $0.day.timeIntervalSinceReferenceDate,
                    label: $0.day.formatted(date: .abbreviated, time: .omitted),
                    value: $0.value
                )
            },
            isContinuous: false,
            formatValue: { [unit = strand.unit] in ChartTakeaway.reading($0, unit: unit) }
        )
    }
}
