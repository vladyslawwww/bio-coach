import Accessibility
import SwiftUI

/// Gives VoiceOver users the audio graph and exact values behind a chart.
struct BioChartDescriptor: AXChartDescriptorRepresentable {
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
    var isContinuous = true
    let formatValue: (Double) -> String

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: horizontalAxis,
            yAxis: verticalAxis,
            series: [series]
        )
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.title = title
        descriptor.summary = summary
        descriptor.xAxis = horizontalAxis
        descriptor.yAxis = verticalAxis
        descriptor.series = [series]
    }

    private var horizontalAxis: AXNumericDataAxisDescriptor {
        let pairs = points.map { ($0.position, $0.label) }
        let labels = Dictionary(pairs, uniquingKeysWith: { first, _ in first })
        return AXNumericDataAxisDescriptor(
            title: horizontalTitle,
            range: Self.range(of: points.map(\.position)),
            gridlinePositions: []
        ) { labels[$0] ?? "" }
    }

    private var verticalAxis: AXNumericDataAxisDescriptor {
        AXNumericDataAxisDescriptor(
            title: verticalTitle,
            range: Self.range(of: points.map(\.value)),
            gridlinePositions: [],
            valueDescriptionProvider: formatValue
        )
    }

    private var series: AXDataSeriesDescriptor {
        AXDataSeriesDescriptor(
            name: title,
            isContinuous: isContinuous,
            dataPoints: points.map { AXDataPoint(x: $0.position, y: $0.value, label: $0.label) }
        )
    }

    private static func range(of values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0 ... 1 }
        return low < high ? low ... high : (low - 1) ... (high + 1)
    }
}

extension BioChartDescriptor.Point {
    init(date: Date, value: Double) {
        self.init(
            position: date.timeIntervalSinceReferenceDate,
            label: date.formatted(date: .abbreviated, time: .omitted),
            value: value
        )
    }
}
