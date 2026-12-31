import BioCoachDomain
import BioCoachSync
import SwiftUI

struct SetFormView: View {
    @Bindable var model: WatchLoggerModel

    var body: some View {
        VStack(spacing: 8) {
            Picker("Exercise", selection: $model.form.exerciseName) {
                ForEach(WatchLoggerModel.exerciseNames, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("biocoach.watch.exercise")

            Stepper(
                value: Binding(get: { model.form.loadKg }, set: { model.form.setLoad($0) }),
                in: 0 ... WatchSetFormState.maxLoadKg,
                step: WatchSetFormState.loadStepKg
            ) {
                StepperValue(value: formatLoad(model.form.loadKg), unit: "kg")
            }
            .accessibilityIdentifier("biocoach.watch.load")

            Stepper(
                value: Binding(get: { model.form.reps }, set: { model.form.setReps($0) }),
                in: 1 ... WatchSetFormState.maxReps
            ) {
                StepperValue(value: "\(model.form.reps)", unit: "reps")
            }
            .accessibilityIdentifier("biocoach.watch.reps")

            Stepper(
                value: Binding(get: { model.form.rir }, set: { model.form.setRIR($0) }),
                in: 0 ... 5
            ) {
                StepperValue(value: "\(model.form.rir)", unit: "in reserve")
            }
            .accessibilityIdentifier("biocoach.watch.rir")

            Button(model.editingSetID == nil ? "Log set" : "Update set") { Task { await model.saveSet() } }
                .buttonStyle(WatchPrimaryButtonStyle())
                .accessibilityIdentifier("biocoach.watch.saveSet")
            if model.editingSetID != nil {
                Button("Cancel edit") { model.cancelEditing() }
                    .accessibilityIdentifier("biocoach.watch.cancelEdit")
            }
            NavigationLink("Technique and feel") { SetDetailView(model: model) }
                .accessibilityIdentifier("biocoach.watch.details")
        }
    }
}

/// The number on one line with its unit under it. The system's own label wraps at Watch sizes.
private struct StepperValue: View {
    let value: String
    let unit: String

    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(SpindleType.display(.title2)).monospacedDigit()
            Text(unit).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

func formatLoad(_ kg: Double) -> String {
    kg.formatted(.number.precision(.fractionLength(0 ... 1)))
}
