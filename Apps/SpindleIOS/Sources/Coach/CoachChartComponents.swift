import Charts
import OpenUI
import SpindleAnalytics
import SpindleCoach
import SwiftUI

extension SpindlePillar: OpenUIChoice {}

/// One number over time.
@OpenUIName("TrendChart")
@OpenUIComponent
struct CoachTrendChart: View {
    var title: String
    var unit: String
    var dates: [String]
    var values: [Double]
    var pillar: SpindlePillar?

    var body: some View {
        if let readings = CoachChartReading.series(dates: dates, values: values) {
            CoachTrendPlot(title: title, unit: unit, readings: readings, accent: pillar.accent)
        } else {
            CoachComponentNotice()
        }
    }
}

private struct CoachTrendPlot: View {
    let title: String
    let unit: String
    let readings: [CoachChartReading]
    let accent: Color
    @State private var selected: CoachChartReading?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            // The takeaway keeps its space while a reading is selected, so the chart does not jump.
            Text(takeaway ?? " ")
                .opacity(selected == nil ? 1 : 0)
                .accessibilityHidden(selected != nil)
                .overlay(alignment: .topLeading) {
                    if let selected {
                        Text(describe(selected))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(SpindlePalette.inkMuted)
            Chart {
                if let selected {
                    RuleMark(x: .value("Selected date", selected.date))
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                ForEach(Array(readings.enumerated()), id: \.offset) { _, reading in
                    LineMark(x: .value("Date", reading.date), y: .value(title, reading.value))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .accessibilityLabel(day(reading))
                        .accessibilityValue(ChartTakeaway.reading(reading.value, unit: unit))
                    PointMark(x: .value("Date", reading.date), y: .value(title, reading.value))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(accent)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: axisDates) { mark in
                    AxisValueLabel(
                        format: .dateTime.day().month(),
                        anchor: mark.index == 0 ? .topLeading : .topTrailing
                    )
                }
            }
            // A tap, because holding down opens the message menu around the chart.
            .chartGesture { chart in
                SpatialTapGesture().onEnded { tap in
                    let reading = chart.value(atX: tap.location.x, as: Date.self).flatMap(nearest)
                    selected = reading == selected ? nil : reading
                }
            }
            .frame(height: 180)
            .accessibilityChartDescriptor(chartDescriptor)
        }
    }

    private var takeaway: String? {
        ChartTakeaway.sentence(values: readings.map(\.value), unit: unit, noun: "reading")
    }

    /// Only the two ends, so labels never collide or get cut off at large text sizes.
    private var axisDates: [Date] {
        readings.count > 1 ? [readings.first, readings.last].compactMap { $0?.date } : readings.map(\.date)
    }

    private func nearest(to date: Date) -> CoachChartReading? {
        readings.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    private func describe(_ reading: CoachChartReading) -> String {
        "\(day(reading)): \(ChartTakeaway.reading(reading.value, unit: unit))"
    }

    private func day(_ reading: CoachChartReading) -> String {
        reading.date.formatted(date: .abbreviated, time: .omitted)
    }

    private var chartDescriptor: SpindleChartDescriptor {
        SpindleChartDescriptor(
            title: title,
            summary: takeaway,
            horizontalTitle: "Date",
            verticalTitle: "\(title), \(unit)",
            points: readings.map { .init(date: $0.date, value: $0.value) },
            formatValue: { ChartTakeaway.reading($0, unit: unit) }
        )
    }
}

/// Amounts compared side by side.
@OpenUIName("BarChart")
@OpenUIComponent
struct CoachBarChart: View {
    var title: String
    var unit: String
    var labels: [String]
    var values: [Double]
    var pillar: SpindlePillar?

    var body: some View {
        if let bars = CoachChartBar.series(labels: labels, values: values) {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(bars, id: \.label) { bar in
                    VStack(alignment: .leading, spacing: 4) {
                        ViewThatFits(in: .horizontal) {
                            HStack { barText(bar, spacer: true) }
                            VStack(alignment: .leading) { barText(bar, spacer: false) }
                        }
                        CoachBarShape(fraction: bar.fraction)
                            .fill(pillar.accent)
                            .frame(height: 10)
                            .background(SpindlePalette.surfaceSunken, in: Capsule())
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            CoachComponentNotice()
        }
    }

    @ViewBuilder
    private func barText(_ bar: CoachChartBar, spacer: Bool) -> some View {
        Text(bar.label).font(.subheadline)
        if spacer {
            Spacer(minLength: SpindleSpacing.sm)
        }
        Text(ChartTakeaway.reading(bar.value, unit: unit))
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
    }
}

private struct CoachBarShape: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        // A tiny amount still shows as a dot, so it never looks like nothing.
        let width = max(rect.height, rect.width * fraction)
        return Path(
            roundedRect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height),
            cornerRadius: rect.height / 2
        )
    }
}

struct CoachComponentNotice: View {
    var body: some View {
        Label("Part of this reply could not be shown.", systemImage: "exclamationmark.circle")
            .font(.footnote)
            .foregroundStyle(SpindlePalette.inkMuted)
    }
}

private extension SpindlePillar? {
    var accent: Color {
        self?.color ?? SpindlePalette.strength
    }
}
