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
            HStack(alignment: .center, spacing: BioSpacing.xs) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .bioIconBadge(color: accent, size: 28)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
            }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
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
