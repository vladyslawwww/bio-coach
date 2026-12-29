import BioCoachAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    var accessibleFilters: some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Picker("Analysis", selection: $selectedLens) {
                ForEach(AnalyticsLens.allCases) { lens in Text(lens.title).tag(lens) }
            }
            Picker("Date range", selection: $selectedRange) {
                ForEach(AnalyticsTimeRange.allCases) { range in Text(range.shortLabel).tag(range) }
            }
            modePicker
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(lensAccent)
    }

    var lensPicker: some View {
        HStack(spacing: 6) {
            ForEach(AnalyticsLens.allCases) { lens in
                let isSelected = selectedLens == lens
                Button { selectedLens = lens } label: {
                    HStack(spacing: 5) {
                        Image(systemName: lens.systemImage).font(.caption2.weight(.bold))
                        Text(lens.title).font(.caption.weight(.semibold)).lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(isSelected ? lensAccent : BioColor.surfaceCard, in: Capsule())
                    .foregroundStyle(isSelected ? selectedPillTextColor : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    var rangeAndModeRow: some View {
        HStack(spacing: BioSpacing.sm) {
            HStack(spacing: 4) {
                ForEach(AnalyticsTimeRange.allCases) { range in
                    let active = selectedRange == range
                    Button(range.shortLabel) { selectedRange = range }
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(active ? lensAccent.opacity(0.22) : Color.clear, in: Capsule())
                        .foregroundStyle(active ? lensAccent : .secondary)
                        .buttonStyle(.plain)
                }
            }
            Spacer()
            modePicker
        }
    }

    private var modePicker: some View {
        Picker("Mode", selection: $visualMode) {
            ForEach(availableModes) { mode in Text(mode.rawValue).tag(mode) }
        }
        .pickerStyle(.menu)
        .tint(lensAccent)
    }

    private var selectedPillTextColor: Color {
        colorScheme == .dark ? BioColor.canvasPrimary : .white
    }
}
