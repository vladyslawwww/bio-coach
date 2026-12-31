import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension FitNotesExerciseSheet {
    func lastSessionStrip(_ prior: ExerciseSessionRecord) -> some View {
        BioSurfaceCard(tint: BioColor.longevity) {
            HStack {
                Label(
                    "Last · \(prior.date.formatted(.dateTime.month(.abbreviated).day()))",
                    systemImage: "clock.arrow.circlepath"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Spacer()
                Text("Tap set to fill")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(prior.sets) { set in
                        Button {
                            loadKg = set.loadKg
                            reps = set.reps
                            rir = set.rir
                            isWarmup = set.isWarmup
                        } label: {
                            Text("\(formatKg(set.loadKg)) × \(set.reps)")
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(BioColor.surfaceSunken, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    var inputCard: some View {
        BioSurfaceCard(tint: BioColor.strength) {
            weightAdjusterRow
            repsAdjusterRow
            optionalControlsRow
            trainingEquipmentControls
            TextField("Optional note (e.g. pause rep, belt)", text: $note)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(BioColor.surfaceSunken, in: Capsule())

            HStack(spacing: BioSpacing.sm) {
                Button {
                    Task { await saveOrUpdateSet() }
                } label: {
                    Label(
                        editingEntry == nil ? "Save Set" : "Update Set",
                        systemImage: "checkmark.circle.fill"
                    )
                }
                .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))

                if editingEntry != nil {
                    Button("Cancel") { editingEntry = nil }
                        .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.physique))
                        .frame(width: 96)
                }
            }
        }
    }

    private var weightAdjusterRow: some View {
        HStack(spacing: BioSpacing.sm) {
            Text("Weight (kg)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            stepCircleButton(systemImage: "minus") { loadKg = max(0, loadKg - loadStepKg) }
            TextField("0", value: $loadKg, format: .number.precision(.fractionLength(0 ... 2)))
                .keyboardType(.decimalPad)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .frame(width: 72)
                .padding(.vertical, 6)
                .background(BioColor.surfaceSunken, in: Capsule())
            stepCircleButton(systemImage: "plus") { loadKg = min(500, loadKg + loadStepKg) }
            Button { showPlates = true } label: {
                Image(systemName: "circle.grid.cross")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(BioColor.surfaceSunken, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Plate Calculator")
        }
    }

    private var repsAdjusterRow: some View {
        HStack(spacing: BioSpacing.sm) {
            Text("Reps")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            stepCircleButton(systemImage: "minus") { reps = max(1, reps - 1) }
            TextField("10", value: $reps, format: .number)
                .keyboardType(.numberPad)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .frame(width: 72)
                .padding(.vertical, 6)
                .background(BioColor.surfaceSunken, in: Capsule())
            stepCircleButton(systemImage: "plus") { reps = min(100, reps + 1) }
            Color.clear.frame(width: 36, height: 36)
        }
    }

    private func stepCircleButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.headline.bold())
                .frame(width: 44, height: 44)
                .background(BioColor.surfaceSunken, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var optionalControlsRow: some View {
        HStack(spacing: BioSpacing.xs) {
            Menu {
                ForEach(0 ... 5, id: \.self) { value in
                    Button("RIR \(value)") { rir = value }
                }
            } label: {
                Text("RIR \(rir)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BioColor.surfaceSunken, in: Capsule())
            }

            Button { isWarmup.toggle() } label: {
                Text("Warmup")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isWarmup ? BioColor.consistency.opacity(0.22) : BioColor.surfaceSunken,
                        in: Capsule()
                    )
                    .foregroundStyle(isWarmup ? BioColor.consistency : .secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Menu {
                ForEach([60, 90, 120, 180], id: \.self) { sec in
                    Button("Rest \(sec)s") { restSeconds = sec }
                }
            } label: {
                Label("\(restSeconds)s", systemImage: "timer")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BioColor.surfaceSunken, in: Capsule())
            }
        }
    }
}
