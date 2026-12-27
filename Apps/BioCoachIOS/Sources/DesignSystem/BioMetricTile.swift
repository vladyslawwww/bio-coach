import Charts
import SwiftUI

struct BioSparklinePoint: Identifiable, Sendable {
    let index: Int
    let value: Double

    var id: Int {
        index
    }
}

struct BioMetricTile: View {
    let title: String
    let value: String
    let subtitle: String?
    let systemImage: String
    let accent: Color
    let sparkline: [BioSparklinePoint]

    init(
        title: String,
        value: String,
        subtitle: String? = nil,
        systemImage: String,
        accent: Color,
        sparkline: [BioSparklinePoint] = []
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accent = accent
        self.sparkline = sparkline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            HStack(alignment: .center, spacing: BioSpacing.xs) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .bioIconBadge(color: accent, size: 30)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(2)
                }
            }
            if sparkline.count >= 2 {
                Chart(sparkline) { point in
                    AreaMark(
                        x: .value("Day", point.index),
                        y: .value("Value", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accent.opacity(0.28), accent.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Day", point.index),
                        y: .value("Value", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.25, lineCap: .round))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 34)
                .accessibilityHidden(true)
            }
        }
        .padding(BioSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 124, maxHeight: .infinity, alignment: .topLeading)
        .bioCardChrome(radius: BioRadius.card)
    }
}
