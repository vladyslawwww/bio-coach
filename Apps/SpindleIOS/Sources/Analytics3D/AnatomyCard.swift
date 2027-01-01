import SpindleAnalytics
import SpindleDomain
import SwiftUI

struct AnatomyCard: View {
    let input: HistoricalAnalytics3DEngine.Input
    let goal: BodyGoal?
    let range: AnalyticsTimeRange
    @Binding var selection: MuscleGroup?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @Environment(\.dynamicTypeSize) var typeSize
    @State var preview = false
    @State var shapeTargets: [BodyMeasurementKind: Double] = [:]
    @State private var reset = 0
    @State private var showsBack = false

    var body: some View {
        let snapshot = AnatomySnapshot(
            measurements: input.measurements,
            goal: goal,
            through: input.referenceDate
        )
        SpindleSurfaceCard {
            Text("Muscle map").font(.headline)
            scenario(snapshot)
            AnatomyScene(
                snapshot: snapshot,
                shapeTargets: preview ? shapeTargets : [:],
                backFacing: showsBack,
                dark: colorScheme == .dark,
                reduceMotion: reduceMotion || sensorySafe,
                selection: $selection
            )
            .id(reset)
            .frame(height: 340)
            .background(SpindlePalette.surfaceSunken)
            .accessibilityHidden(true)
            Text("Drag to rotate. Pinch to zoom. Tap a muscle to see its working sets.")
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            ViewThatFits(in: .horizontal) {
                HStack { facingPicker; musclePicker; Spacer(); resetButton }
                VStack(alignment: .leading) {
                    HStack { facingPicker; Spacer(); resetButton }
                    musclePicker
                }
            }
            if let group = input.trainingMuscle {
                history(group)
            }
            measurements(snapshot)
        }
    }

    private var musclePicker: some View {
        Picker("Muscle group", selection: $selection) {
            Text("All muscles").tag(nil as MuscleGroup?)
            ForEach(MuscleGroup.allCases) { group in
                Text(group.displayName).tag(Optional(group))
            }
        }
        .pickerStyle(.menu)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("anatomy.muscle")
    }

    private var resetButton: some View {
        Button("Reset view") {
            showsBack = false
            reset += 1
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("anatomy.reset")
    }

    private var facingPicker: some View {
        Picker("Anatomy view", selection: $showsBack) {
            Text("Front").tag(false)
            Text("Back").tag(true)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("anatomy.facing")
    }

    @ViewBuilder private func history(_ group: MuscleGroup) -> some View {
        let sessions = HistoricalAnalytics3DEngine.trainingSlices(
            range: range,
            input: input,
            muscle: group
        ).reversed()
        if sessions.isEmpty {
            Text("No \(group.displayName) working sets in this range.").font(.subheadline)
        } else {
            let count = sessions.count == 1 ? "1 workout" : "\(sessions.count) workouts"
            DisclosureGroup("\(group.displayName) · \(count)") {
                LazyVStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                    ForEach(Array(sessions.enumerated()), id: \.offset) { _, session in
                        Text(session.date.formatted()).font(.subheadline.bold())
                        ForEach(session.sets) { set in
                            let load = set.loadKg.formatted()
                            Text("\(set.exerciseName) · \(load) kg × \(set.reps) · \(set.rir) in reserve")
                        }
                    }
                }
            }
            .accessibilityIdentifier("anatomy.history")
        }
    }
}
