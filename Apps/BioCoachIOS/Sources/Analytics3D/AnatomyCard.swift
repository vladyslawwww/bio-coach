import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct AnatomyCard: View {
    let input: HistoricalAnalytics3DEngine.Input
    let goals: ProgressGoals
    let range: AnalyticsTimeRange
    @Binding var selection: MuscleGroup?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.dynamicTypeSize) var typeSize
    @State var preview = false
    @State var shapeTargets: [BodyMeasurementKind: Double] = [:]
    @State private var reset = 0
    @State private var showsBack = false

    var body: some View {
        let snapshot = AnatomySnapshot(
            measurements: input.measurements,
            goals: goals,
            through: input.referenceDate
        )
        BioSurfaceCard(tint: BioColor.strength) {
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
            .accessibilityHidden(true)
            Text("Drag to rotate. Pinch to zoom. Tap a muscle to see its working sets.")
                .font(.caption).foregroundStyle(.secondary)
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

    @ViewBuilder private func measurements(_ snapshot: AnatomySnapshot) -> some View {
        if snapshot.readings.isEmpty {
            Text("Neutral proportions. No measurements recorded.").font(.caption)
        } else {
            if let fat = snapshot.readings.first(where: { $0.kind == .bodyFatPercent }) {
                Text(
                    fat.tapeMethod == nil
                        ? "Recorded body fat: \(fat.value.formatted())%"
                        : "Tape estimate: \(fat.value.formatted())% body fat"
                )
            }
            DisclosureGroup("Measurement sources") {
                Text(
                    "Measurements and body-fat data shape this illustration; it does not predict your body."
                )
                ForEach(snapshot.readings) { reading in
                    VStack(alignment: .leading) {
                        Text(
                            "\(reading.kind.displayName) · \(reading.value.formatted()) \(reading.kind.unit)"
                        )
                        Text("\(reading.recordedAt.formatted()) · \(reading.source.rawValue)")
                        if let method = reading.tapeMethod {
                            Text("Tape estimate · \(method.rawValue)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.subheadline)
            .accessibilityIdentifier("anatomy.sources")
        }
        AnatomyComparisonDetails(readings: snapshot.readings)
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
                LazyVStack(alignment: .leading, spacing: BioSpacing.sm) {
                    ForEach(Array(sessions.enumerated()), id: \.offset) { _, session in
                        Text(session.date.formatted()).font(.subheadline.bold())
                        ForEach(session.sets) { set in
                            let load = set.loadKg.formatted()
                            Text("\(set.exerciseName) · \(load) kg × \(set.reps) · RIR \(set.rir)")
                        }
                    }
                }
            }
            .accessibilityIdentifier("anatomy.history")
        }
    }
}
