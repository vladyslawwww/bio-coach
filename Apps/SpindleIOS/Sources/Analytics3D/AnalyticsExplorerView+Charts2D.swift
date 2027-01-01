import Charts
import SpindleAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    var detailChart2DCard: some View {
        MetricHistoryChart(
            metrics: AnalyticsMetric.series(report: report, input: analyticsInput),
            accent: lensAccent
        )
        .id(selectedLens)
    }
}

private struct MetricHistoryChart: View {
    let metrics: [AnalyticsMetric]
    let accent: Color
    @State private var selection: String?
    @State private var date: Date?

    var body: some View {
        if
            let metric = metrics.first(where: { $0.id == selection })
            ?? metrics.first(where: { !$0.samples.isEmpty }) ?? metrics.first
        {
            selector(metric)
            HStack {
                Text(metric.title).font(.headline)
                Spacer()
                Text(metric.direction).font(.footnote.weight(.medium))
                    .padding(6).background(accent.opacity(0.1), in: Capsule())
            }
            if metric.samples.isEmpty {
                Text("No readings for this period.").foregroundStyle(SpindlePalette.inkMuted)
                    .frame(minHeight: 120)
            } else {
                summary(metric)
                chart(metric).frame(height: 225)
                if metric.samples.contains(where: { $0.trend != nil }) {
                    Label("Smoothed weight", systemImage: "line.diagonal")
                        .font(.footnote).foregroundStyle(SpindlePalette.ink)
                }
            }
        }
    }

    private func summary(_ metric: AnalyticsMetric) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let takeaway = metric.takeaway {
                Text(takeaway).font(.subheadline.weight(.medium))
            }
            Text(metric.averageLabel)
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selector(_ active: AnalyticsMetric) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(metrics) { metric in
                    let selected = active.id == metric.id
                    Button(metric.title) {
                        date = nil
                        selection = metric.id
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(
                        selected ? AnyShapeStyle(accent.opacity(0.18)) :
                            AnyShapeStyle(SpindlePalette.surfaceSunken),
                        in: Capsule()
                    )
                    .foregroundStyle(selected ? accent : .primary)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func chart(_ metric: AnalyticsMetric) -> some View {
        let nearest = date.flatMap { cursor in
            metric.samples
                .min { abs($0.date.timeIntervalSince(cursor)) < abs($1.date.timeIntervalSince(cursor)) }
        }
        return Chart {
            RuleMark(y: .value("Average", metric.average))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(SpindlePalette.inkMuted)
            ForEach(metric.samples) { sample in
                LineMark(
                    x: .value("Date", sample.date),
                    y: .value(metric.title, sample.value),
                    series: .value("Series", metric.title)
                )
                .foregroundStyle(accent).lineStyle(StrokeStyle(lineWidth: 2))
                if metric.samples.count < 40 {
                    PointMark(x: .value("Date", sample.date), y: .value(metric.title, sample.value))
                        .symbolSize(20).foregroundStyle(accent)
                }
                if let trend = sample.trend {
                    LineMark(
                        x: .value("Date", sample.date),
                        y: .value("Trend", trend),
                        series: .value("Series", "Trend")
                    )
                    .foregroundStyle(SpindlePalette.ink)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 3]))
                }
            }
            if let nearest {
                readout(nearest, metric: metric)
            }
        }
        .chartXSelection(value: $date)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(metric.unit, position: .leading)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .padding(.top, 26)
        .accessibilityChartDescriptor(metric.chartDescriptor)
    }

    @ChartContentBuilder
    private func readout(_ nearest: AnalyticsMetric.Sample, metric: AnalyticsMetric) -> some ChartContent {
        RuleMark(x: .value("Selected date", nearest.date))
            .foregroundStyle(accent.opacity(0.5))
            .annotation(position: .top, overflowResolution: .init(
                x: .fit(to: .chart),
                y: .disabled
            )) {
                let day = nearest.date.formatted(date: .abbreviated, time: .omitted)
                Text("\(day) · \(metric.formatted(nearest.value))")
                    .font(.footnote.bold()).monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .padding(8).background(SpindlePalette.surfaceSunken, in: Capsule())
            }
        PointMark(x: .value("Date", nearest.date), y: .value(metric.title, nearest.value))
            .foregroundStyle(accent).symbolSize(65)
    }
}
