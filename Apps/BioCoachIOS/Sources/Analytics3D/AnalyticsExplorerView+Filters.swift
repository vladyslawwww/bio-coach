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
    }

    var lensPicker: some View {
        HStack(spacing: 6) {
            ForEach(AnalyticsLens.allCases) { lens in
                let isSelected = selectedLens == lens
                Button { selectedLens = lens } label: {
                    HStack(spacing: 5) {
                        Image(systemName: lens.systemImage).font(.footnote.weight(.bold))
                        Text(lens.title).font(.footnote.weight(.semibold)).lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(isSelected ? BioColor.ink : BioColor.surfaceCard, in: Capsule())
                    .foregroundStyle(isSelected ? BioColor.canvasPrimary : BioColor.ink)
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
                        .font(.footnote.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(active ? BioColor.ink : Color.clear, in: Capsule())
                        .foregroundStyle(active ? BioColor.canvasPrimary : BioColor.inkMuted)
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
    }
}
