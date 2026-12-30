import BioCoachDomain
import SwiftUI

extension FitNotesRoutinesSheet {
    var timeBudgetHeader: some View {
        BioSurfaceCard(tint: BioColor.strength) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Time in gym (MVS)")
                        .font(.subheadline.weight(.semibold))
                    Text(timeBudgetMinutes == nil
                        ? "Full routine volume"
                        : "Squeezes highest-SFR sets into \(timeBudgetMinutes ?? 30) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if timeBudgetMinutes != nil {
                    Button("Full") { timeBudgetMinutes = nil }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }
            }
            presetButtons
            if let minutes = timeBudgetMinutes {
                Stepper(
                    "Gym budget: \(minutes) min",
                    value: Binding(
                        get: { minutes },
                        set: { timeBudgetMinutes = $0 }
                    ),
                    in: 10 ... 120,
                    step: 5
                )
                .font(.caption.weight(.semibold))
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .listRowBackground(Color.clear)
    }

    private var presetButtons: some View {
        let presets = Array(Set([20, 30, 45, 60, defaultMVSMinutes])).sorted()
        return HStack(spacing: 6) {
            budgetPill(label: "Full", minutes: nil)
            ForEach(presets, id: \.self) { mins in
                budgetPill(label: "\(mins)m", minutes: mins)
            }
        }
    }

    private func budgetPill(label: String, minutes: Int?) -> some View {
        let selected = timeBudgetMinutes == minutes
        return Button(label) {
            timeBudgetMinutes = minutes
        }
        .font(.caption.weight(.semibold))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            selected ? BioColor.strength.opacity(0.2) : BioColor.surfaceSunken,
            in: Capsule()
        )
        .foregroundStyle(selected ? BioColor.strength : .secondary)
        .buttonStyle(.plain)
    }
}
