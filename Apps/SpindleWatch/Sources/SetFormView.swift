import SpindleDomain
import SpindleSync
import SwiftUI

struct SetFormView: View {
    @Bindable var model: WatchLoggerModel

    var body: some View {
        VStack(spacing: 8) {
            Picker("Exercise", selection: Binding(
                get: { model.form.exerciseName }, set: { model.choose($0) }
            )) {
                ForEach(model.exerciseNames, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("spindle.watch.exercise")

            Group {
                Stepper {
                    StepperValue(value: formatLoad(model.form.loadKg), unit: "kg")
                } onIncrement: {
                    model.form.stepLoad(up: true)
                } onDecrement: {
                    model.form.stepLoad(up: false)
                }
                .accessibilityIdentifier("spindle.watch.load")

                Stepper(
                    value: Binding(get: { model.form.reps }, set: { model.form.setReps($0) }),
                    in: 1 ... WatchSetFormState.maxReps
                ) {
                    StepperValue(value: "\(model.form.reps)", unit: "reps")
                }
                .accessibilityIdentifier("spindle.watch.reps")

                Stepper(
                    value: Binding(get: { model.form.rir }, set: { model.form.setRIR($0) }),
                    in: 0 ... 5
                ) {
                    StepperValue(value: "\(model.form.rir)", unit: "in reserve")
                }
                .accessibilityIdentifier("spindle.watch.rir")
            }
            // The symbols on these buttons are white, so they would vanish on ink.
            .tint(SpindleColor.hairline)

            Button(model.editingSetID == nil ? "Log set" : "Update set") { Task { await model.saveSet() } }
                .buttonStyle(WatchPrimaryButtonStyle())
                .accessibilityIdentifier("spindle.watch.saveSet")
            if model.editingSetID != nil {
                Button("Cancel edit") { model.cancelEditing() }
                    .accessibilityIdentifier("spindle.watch.cancelEdit")
            }
            NavigationLink("Technique and feel") { SetDetailView(model: model) }
                .accessibilityIdentifier("spindle.watch.details")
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
    kg.formatted(.number.precision(.fractionLength(0 ... 2)))
}
