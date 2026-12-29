import BioCoachAnalytics
import SwiftUI

struct HealthTileReading: View {
    @ScaledMetric(relativeTo: .caption) private var captionHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .title3) private var valueHeight: CGFloat = 26
    let icon: String
    let title: String
    let value: String
    let subtitle: String
    let direction: MetricDirectionality

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(BioColor.strength).accessibilityHidden(true)
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: direction.arrowSymbol)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(direction.shortLabel)
            }
            .font(.caption.weight(.semibold))
            .frame(height: captionHeight)
            Text(value).font(.system(.title3, design: .rounded, weight: .bold))
                .frame(height: valueHeight)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                .frame(height: captionHeight)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .contentShape(Rectangle())
    }
}
