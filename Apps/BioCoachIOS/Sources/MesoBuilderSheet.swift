import BioCoachDomain
import SwiftUI

/// Native SwiftUI sheet for creating, updating, or clearing a science-based hypertrophy mesocycle.
struct MesoBuilderSheet: View {
    let existingPlan: MesocyclePlan?
    let onSave: (MesocycleSplitTemplate, Int, MuscleGroup?) -> Void
    let onClear: () -> Void
    let onCancel: () -> Void

    @State private var template: MesocycleSplitTemplate
    @State private var totalWeeks: Int
    @State private var focusMuscle: MuscleGroup?

    init(
        existingPlan: MesocyclePlan?,
        onSave: @escaping (MesocycleSplitTemplate, Int, MuscleGroup?) -> Void,
        onClear: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.existingPlan = existingPlan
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
                splitSection
                progressionSection
                actionsSection
            }
            .navigationTitle("Meso Builder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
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
            Stepper(value: $totalWeeks, in: 4 ... 8) {
                LabeledContent("Length") {
                    Text("\(totalWeeks) weeks (incl. deload)")
                }
            }
            Picker("Specialization focus", selection: $focusMuscle) {
                Text("Balanced (None)").tag(MuscleGroup?.none)
                ForEach(MuscleGroup.allCases) { muscle in
                    Text(muscle.displayName).tag(Optional(muscle))
                }
            }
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
            Button("Save Mesocycle") {
                onSave(template, totalWeeks, focusMuscle)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.trainingMesoSaveButton)

            if existingPlan != nil {
                Button("Clear Mesocycle", role: .destructive, action: onClear)
                    .accessibilityIdentifier(AccessibilityID.trainingMesoClearButton)
            }
        }
    }
}
