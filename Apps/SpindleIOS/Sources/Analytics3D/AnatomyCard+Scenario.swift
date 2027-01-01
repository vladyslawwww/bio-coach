import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AnatomyCard {
    @ViewBuilder
    func scenario(_ snapshot: AnatomySnapshot) -> some View {
        if typeSize.isAccessibilitySize {
            scenarioPicker.pickerStyle(.menu)
        } else {
            scenarioPicker.pickerStyle(.segmented)
        }

        if preview {
            if let goal = snapshot.weeklyGoalKg {
                LabeledContent("One week at your weight goal", value: "\(goal.formatted()) kg")
                    .font(.subheadline)
            }
            DisclosureGroup("Preview measurements") {
                target(.bodyFatPercent, initial: 25, limits: 5 ... 65, snapshot: snapshot)
                target(.waist, initial: 82, limits: 40 ... 200, snapshot: snapshot)
                target(.chest, initial: 96, limits: 50 ... 200, snapshot: snapshot)
                target(.biceps, initial: 32, limits: 15 ... 80, snapshot: snapshot)
                Button("Reset preview measurements") { shapeTargets.removeAll() }
                    .disabled(shapeTargets.isEmpty)
            }
            .font(.subheadline)
            .accessibilityIdentifier("anatomy.previewMeasurements")
            Text(
                "Illustrative preview only; cannot predict your shape or body composition. " +
                    "Preview measurements are temporary."
            )
            .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        } else {
            Text("Illustrative proportions from your measurements.")
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private var scenarioPicker: some View {
        Picker("Body scenario", selection: $preview) {
            Text("Current").tag(false)
            Text("Goal preview").tag(true)
        }
        .accessibilityIdentifier("anatomy.scenario")
    }

    private func target(
        _ kind: BodyMeasurementKind,
        initial: Double,
        limits: ClosedRange<Double>,
        snapshot: AnatomySnapshot
    ) -> some View {
        let baseline = snapshot.readings.first(where: { $0.kind == kind })?.value ?? initial
        let value = Binding(
            get: { shapeTargets[kind] ?? min(limits.upperBound, max(limits.lowerBound, baseline)) },
            set: { shapeTargets[kind] = $0 }
        )
        let number = value.wrappedValue.formatted(.number.precision(.fractionLength(0 ... 1)))
        return Stepper(value: value, in: limits) {
            Text("\(kind.displayName) · \(number) \(kind.unit)")
        }
    }
}
