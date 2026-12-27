import BioCoachDomain
import SwiftUI

/// Native SwiftUI sheet for creating, updating, restarting, or clearing a hypertrophy mesocycle.
struct MesoBuilderSheet: View {
    let existingPlan: MesocyclePlan?
    let isPersisting: Bool
    let errorMessage: String?
    let onSave: (MesocycleSplitTemplate, Int, MuscleGroup?, Bool) -> Void
    let onClear: () -> Void
    let onCancel: () -> Void

    @State private var template: MesocycleSplitTemplate
    @State private var totalWeeks: Int
    @State private var focusMuscle: MuscleGroup?

    init(
        existingPlan: MesocyclePlan?,
        isPersisting: Bool = false,
        errorMessage: String? = nil,
        onSave: @escaping (MesocycleSplitTemplate, Int, MuscleGroup?, Bool) -> Void,
        onClear: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.existingPlan = existingPlan
        self.isPersisting = isPersisting
        self.errorMessage = errorMessage
        self.onSave = onSave
        self.onClear = onClear
        self.onCancel = onCancel
        _template = State(initialValue: existingPlan?.template ?? .upperLower4x)
        _totalWeeks = State(initialValue: existingPlan?.totalWeeks ?? 5)
        _focusMuscle = State(initialValue: existingPlan?.focusMuscles.first)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                splitSection
                progressionSection
                actionsSection
            }
            .navigationTitle("Meso Builder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .disabled(isPersisting)
                        .accessibilityIdentifier(AccessibilityID.trainingMesoCancelButton)
                }
            }
        }
    }

    private var splitSection: some View {
        Section("Split template") {
            Picker("Split", selection: $template) {
                ForEach(MesocycleSplitTemplate.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .disabled(isPersisting)
            Stepper(value: $totalWeeks, in: 4 ... 8) {
                LabeledContent("Length") {
                    Text("\(totalWeeks) weeks (incl. deload)")
                }
            }
            .disabled(isPersisting)
            Picker("Specialization focus", selection: $focusMuscle) {
                Text("Balanced (None)").tag(MuscleGroup?.none)
                ForEach(MuscleGroup.allCases) { muscle in
                    Text(muscle.displayName).tag(Optional(muscle))
                }
            }
            .disabled(isPersisting)
        }
    }

    private var progressionSection: some View {
        Section("RIR wave preview") {
            Text("\(template.daysPerWeek) planned sessions per week, ramping 3 RIR down to 0 RIR.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Week \(totalWeeks) automatically deloads to 4 RIR and half set volume.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var actionsSection: some View {
        Section {
            Button(isPersisting ? "Saving..." : "Save Mesocycle") {
                onSave(template, totalWeeks, focusMuscle, false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isPersisting)
            .accessibilityIdentifier(AccessibilityID.trainingMesoSaveButton)

            if existingPlan != nil {
                Button("Restart at Week 1") {
                    onSave(template, totalWeeks, focusMuscle, true)
                }
                .disabled(isPersisting)
                .accessibilityIdentifier(AccessibilityID.trainingMesoRestartButton)

                Button("Clear Mesocycle", role: .destructive, action: onClear)
                    .disabled(isPersisting)
                    .accessibilityIdentifier(AccessibilityID.trainingMesoClearButton)
            }
        }
    }
}
