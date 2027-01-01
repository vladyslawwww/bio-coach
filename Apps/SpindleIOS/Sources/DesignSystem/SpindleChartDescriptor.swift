import Accessibility
import SwiftUI

/// Gives VoiceOver users the audio graph and exact values behind a chart.
struct SpindleChartDescriptor: AXChartDescriptorRepresentable {
    struct Point {
        /// Position on the horizontal axis: a time interval for dates, or an index for sets.
        let position: Double
        let label: String
        let value: Double
    }

    let title: String
    let summary: String?
    let horizontalTitle: String
    let verticalTitle: String
    let points: [Point]
    /// A smoothed line drawn over the points, if the chart has one.
    var trend: [Point] = []
    var isContinuous = true
    let formatValue: (Double) -> String

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: horizontalAxis,
            yAxis: verticalAxis,
            series: allSeries
        )
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.title = title
        descriptor.summary = summary
        descriptor.xAxis = horizontalAxis
        descriptor.yAxis = verticalAxis
        descriptor.series = allSeries
    }

    private var horizontalAxis: AXNumericDataAxisDescriptor {
        AXNumericDataAxisDescriptor(
            title: horizontalTitle,
            range: Self.range(of: points.map(\.position)),
            gridlinePositions: []
        ) { position in
            // VoiceOver also asks about positions between the points.
            points.min { abs($0.position - position) < abs($1.position - position) }?.label ?? ""
        }
    }

    private var verticalAxis: AXNumericDataAxisDescriptor {
        AXNumericDataAxisDescriptor(
            title: verticalTitle,
            range: Self.range(of: (points + trend).map(\.value)),
            gridlinePositions: [],
            valueDescriptionProvider: formatValue
        )
    }

    private var allSeries: [AXDataSeriesDescriptor] {
        let readings = series(name: title, points: points, isContinuous: isContinuous)
        return trend.isEmpty
            ? [readings]
            : [readings, series(name: "\(title), smoothed trend", points: trend, isContinuous: true)]
    }

    private func series(name: String, points: [Point], isContinuous: Bool) -> AXDataSeriesDescriptor {
        AXDataSeriesDescriptor(
            name: name,
            isContinuous: isContinuous,
            dataPoints: points.map { AXDataPoint(x: $0.position, y: $0.value, label: $0.label) }
        )
    }

    private static func range(of values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0 ... 1 }
        return low < high ? low ... high : (low - 1) ... (high + 1)
    }
}

extension SpindleChartDescriptor.Point {
    init(date: Date, value: Double) {
        self.init(
            position: date.timeIntervalSinceReferenceDate,
            label: date.formatted(date: .abbreviated, time: .omitted),
            value: value
        )
    }
}
