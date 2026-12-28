import BioCoachDomain
import SwiftUI

extension TrainingWorkoutEditorView {
    func plannedSlotsSection(_ day: MesocycleDay) -> some View {
        Section(day.title) {
            ForEach(day.slots) { slot in
                Button {
                    store.applyPlannedSlot(slot)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slot.exerciseName)
                                .font(.subheadline.bold())
                            Text(
                                "\(slot.targetSets) sets · \(slot.minReps)-\(slot.maxReps) reps"
                                    + " · \(slot.targetRIR) RIR"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.state.draft.exerciseName == slot.exerciseName {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(BioColor.strength)
                        }
                    }
                }
                .disabled(store.state.draft.editingSetID != nil || store.state.isSaving)
            }
        }
    }

    var exerciseToolsRow: some View {
        HStack(spacing: BioSpacing.sm) {
            Button(action: onOpenExercisePicker) {
                Label("Catalog / Swap", systemImage: "arrow.triangle.2.circlepath")
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.strength))
            .disabled(store.state.isSaving || hypertrophy.isPersisting)
            .accessibilityIdentifier(AccessibilityID.trainingExercisePickerButton)
            Button(action: onOpenPlateCalculator) {
                Label("Plates", systemImage: "circle.grid.2x2.fill")
                    .lineLimit(1)
            }
            .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.readiness))
            .disabled(store.state.isSaving)
            .accessibilityIdentifier(AccessibilityID.trainingPlateCalcButton)
        }
    }

    func scrollableChipRow(
        title: String,
        values: [Int],
        accent: Color,
        selection: Binding<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            chipRowHeader(title: title, value: selection.wrappedValue, accent: accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BioSpacing.xs) {
                    ForEach(values, id: \.self) { value in
                        chipButton(
                            title: title,
                            value: value,
                            accent: accent,
                            minWidth: 46,
                            selection: selection
                        )
                    }
                }
            }
        }
    }

    func fixedChipRow(
        title: String,
        values: [Int],
        accent: Color,
        selection: Binding<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            chipRowHeader(title: title, value: selection.wrappedValue, accent: accent)
            HStack(spacing: BioSpacing.xs) {
                ForEach(values, id: \.self) { value in
                    chipButton(
                        title: title,
                        value: value,
                        accent: accent,
                        minWidth: nil,
                        selection: selection
                    )
                }
            }
        }
    }

    private func chipRowHeader(title: String, value: Int, accent: Color) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(value)")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(accent)
        }
    }

    private func chipButton(
        title: String,
        value: Int,
        accent: Color,
        minWidth: CGFloat?,
        selection: Binding<Int>
    ) -> some View {
        let isSelected = selection.wrappedValue == value
        let selectedLabel: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return Button {
            let animation = BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)
            withAnimation(animation) {
                selection.wrappedValue = value
            }
            if !sensorySafe {
                chipFeedbackTick += 1
            }
        } label: {
            Text("\(value)")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .frame(minWidth: minWidth, maxWidth: minWidth == nil ? .infinity : nil, minHeight: 44)
                .foregroundStyle(isSelected ? selectedLabel : .primary)
                .background(
                    Capsule().fill(isSelected ? accent : BioColor.surfaceSunken)
                )
        }
        .buttonStyle(.plain)
        .disabled(store.state.isSaving)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
