import SpindleDomain
import SwiftUI

extension FitNotesRoutinesSheet {
    var timeBudgetHeader: some View {
        SpindleSurfaceCard {
            Text("How long do you have?").font(.body.weight(.semibold))
            Text(timeBudgetMinutes == nil
                ? "Routines are shown in full."
                : "Each routine is cut to its most useful sets.")
                .font(.subheadline)
                .foregroundStyle(SpindlePalette.inkMuted)
            presetButtons
            if let minutes = timeBudgetMinutes {
                Stepper(
                    "\(minutes) minutes",
                    value: Binding(
                        get: { minutes },
                        set: { timeBudgetMinutes = $0 }
                    ),
                    in: 10 ... 120,
                    step: 5
                )
                .font(.subheadline.weight(.semibold))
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
                budgetPill(label: "\(mins)", minutes: mins)
            }
        }
    }

    private func budgetPill(label: String, minutes: Int?) -> some View {
        let selected = timeBudgetMinutes == minutes
        return Button(label) {
            timeBudgetMinutes = minutes
        }
        .font(.footnote.weight(.semibold))
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
        .background(
            selected ? SpindlePalette.ink : SpindlePalette.surfaceSunken,
            in: Capsule()
        )
        .foregroundStyle(selected ? SpindlePalette.canvasPrimary : SpindlePalette.ink)
        .buttonStyle(.plain)
    }
}
