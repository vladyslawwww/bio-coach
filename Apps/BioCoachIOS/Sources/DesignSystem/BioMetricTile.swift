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
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            HStack(spacing: BioSpacing.xs) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .bioIconBadge(color: accent, size: 28)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if sparkline.count >= 2 {
                Chart(sparkline) { point in
                    AreaMark(
                        x: .value("Day", point.index),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(accent.opacity(0.16))
                    LineMark(
                        x: .value("Day", point.index),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 28)
                .accessibilityHidden(true)
            }
        }
        .padding(BioSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .bioCardChrome(radius: BioRadius.card)
    }
}
