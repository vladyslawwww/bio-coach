import BioCoachDomain
import SwiftUI

extension MinimalHealthView {
    private static let checkInTagOptions = [
        "Great Sleep", "High Focus", "Sore", "Wired", "Travel", "Sick",
    ]

    var quickCheckInCard: some View {
        BioSurfaceCard {
            Text("Quick Check-In")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ratingStrip(title: "Mood", value: $mood, accent: BioColor.longevity)
            ratingStrip(title: "Energy", value: $energy, accent: BioColor.consistency)
            ratingStrip(title: "Stress", value: $stress, accent: BioColor.physique)
            tagStrip
        }
    }

    private var tagStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Self.checkInTagOptions, id: \.self) { tag in
                    let active = selectedTags.contains(tag)
                    Button(tag) {
                        if active {
                            selectedTags.remove(tag)
                        } else {
                            selectedTags.insert(tag)
                        }
                        saveCheckIn()
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        active ? BioColor.readiness.opacity(0.22) : BioColor.surfaceSunken,
                        in: Capsule()
                    )
                    .foregroundStyle(active ? BioColor.readiness : .secondary)
                    .buttonStyle(.plain)
                }
            }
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

    private func saveCheckIn() {
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        health.draft.tags = Array(selectedTags).sorted()
        Task {
            if await health.saveCheckIn() {
                feedbackNotice = "Check-in saved"
            } else {
                feedbackNotice = nil
            }
        }
    }
}
