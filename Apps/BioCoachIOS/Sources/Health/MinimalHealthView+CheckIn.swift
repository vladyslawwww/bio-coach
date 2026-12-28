import SwiftUI

extension MinimalHealthView {
    var quickCheckInCard: some View {
        BioSurfaceCard(tint: BioColor.readiness) {
            Text("Quick Check-In")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ratingStrip(title: "Mood", value: $mood, accent: BioColor.longevity)
            ratingStrip(title: "Energy", value: $energy, accent: BioColor.consistency)
            ratingStrip(title: "Stress", value: $stress, accent: BioColor.physique)
        }
    }

    private func ratingStrip(title: String, value: Binding<Int>, accent: Color) -> some View {
        let selectedLabel: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return HStack {
            Text(title)
                .font(.subheadline)
                .frame(width: 58, alignment: .leading)
            Spacer()
            HStack(spacing: 6) {
                ForEach(1 ... 5, id: \.self) { level in
                    let selected = value.wrappedValue == level
                    Button("\(level)") {
                        value.wrappedValue = level
                        saveCheckIn()
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .frame(width: 36, height: 34)
                    .background(selected ? accent : BioColor.surfaceSunken, in: Capsule())
                    .foregroundStyle(selected ? selectedLabel : Color.primary)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    var quickLogBar: some View {
        HStack(spacing: BioSpacing.sm) {
            Button {
                Task {
                    await wellness.logQuickWater(at: Date())
                    feedbackNotice = wellness.status
                }
            } label: {
                Label("Log Water", systemImage: "drop.fill")
            }
            .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.longevity))
            .accessibilityIdentifier(AccessibilityID.healthWaterQuickLog)

            Button {
                Task {
                    await wellness.logQuickSupplement(at: Date())
                    feedbackNotice = wellness.status
                }
            } label: {
                Label("Supplement", systemImage: "pills.fill")
            }
            .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.consistency))
            .accessibilityIdentifier(AccessibilityID.healthSupplementQuickLog)
        }
    }

    private func saveCheckIn() {
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        Task {
            await health.saveCheckIn()
            feedbackNotice = "Check-in saved"
        }
    }
}
