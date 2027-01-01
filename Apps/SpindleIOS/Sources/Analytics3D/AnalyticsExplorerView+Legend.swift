import SpindleAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    var rowLegendStrip: some View {
        let bars = report.bars
        let rows = Set(bars.map(\.rowIndex)).sorted()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(rows, id: \.self) { row in
                    if let bar = bars.first(where: { $0.rowIndex == row }) {
                        let active = isolatedRow == row
                        let color = Chart3DSceneBuilder.color(for: bar.pillarTag)
                        Button {
                            inspected = nil
                            isolatedRow = active ? nil : row
                        } label: {
                            HStack(spacing: 5) {
                                Circle().fill(color).frame(width: 8, height: 8)
                                Text(bar.rowLabel)
                                if active {
                                    Image(systemName: "xmark")
                                }
                            }
                            .font(.footnote.weight(.medium))
                            .padding(9)
                            .background(
                                active ? AnyShapeStyle(color.opacity(0.18)) :
                                    AnyShapeStyle(SpindlePalette.surfaceSunken),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
            }
        }
    }

    var kpiStrip: some View {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : (report.kpis.count > 3 ? 2 : 3)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: count)) {
            ForEach(report.kpis) { kpi in
                SpindleSurfaceCard(padding: SpindleSpacing.sm) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(kpi.title).font(.footnote.weight(.semibold))
                            .foregroundStyle(SpindlePalette.inkMuted)
                            .lineLimit(2, reservesSpace: true)
                        Text(kpi.value)
                            .font(SpindleType.display(.headline))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(kpi.subtitle ?? " ").font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }
}
