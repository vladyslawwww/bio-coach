import BioCoachAnalytics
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
                        let color = Bio3DSceneBuilder.color(for: bar.pillarTag)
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
                            .font(.caption.weight(.medium))
                            .padding(9)
                            .background(active ? color.opacity(0.18) : BioColor.surfaceSunken, in: Capsule())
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
                let accent = Bio3DSceneBuilder.color(for: kpi.pillarTag)
                BioSurfaceCard(tint: accent, padding: BioSpacing.sm) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(kpi.title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .lineLimit(2, reservesSpace: true)
                        Text(kpi.value)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(kpi.subtitle ?? " ").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }
}
