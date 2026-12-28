import BioCoachAnalytics
import Charts
import SwiftUI

extension AnalyticsExplorerView {
    var detailChart2DCard: some View {
        BioSurfaceCard(tint: lensAccent) {
            HStack {
                Text(report.primarySeriesName)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let secondary = report.secondarySeriesName {
                    Text(secondary)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            if report.trendSeries.isEmpty {
                Text("No historical data in \(selectedRange.shortLabel) yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                chartContent
                    .frame(height: 190)
            }
        }
    }

    private var chartContent: some View {
        Chart {
            ForEach(report.trendSeries) { point in
                AreaMark(
                    x: .value("Date", point.label),
                    y: .value(report.primarySeriesName, point.primaryValue)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [lensAccent.opacity(0.32), lensAccent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Date", point.label),
                    y: .value(report.primarySeriesName, point.primaryValue)
                )
                .foregroundStyle(lensAccent)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Date", point.label),
                    y: .value(report.primarySeriesName, point.primaryValue)
                )
                .foregroundStyle(lensAccent)
                .symbolSize(26)

                if let secondary = point.secondaryValue, report.lens == .body {
                    LineMark(
                        x: .value("Date", point.label),
                        y: .value("Trend", secondary)
                    )
                    .foregroundStyle(BioColor.longevity)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, dash: [5, 3]))
                    .interpolationMethod(.catmullRom)
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5))
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
    }
}
