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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var preview = false
    @State private var reset = 0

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
                preview: preview,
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
                HStack { musclePicker; Spacer(); resetButton }
                VStack(alignment: .leading) { musclePicker; resetButton }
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
        .accessibilityIdentifier("anatomy.muscle")
    }

    private var resetButton: some View {
        Button("Reset view") { reset += 1 }
            .accessibilityIdentifier("anatomy.reset")
    }

    @ViewBuilder private func scenario(_ snapshot: AnatomySnapshot) -> some View {
        if let goal = snapshot.weeklyGoalKg {
            if typeSize.isAccessibilitySize {
                scenarioPicker.pickerStyle(.menu)
            } else {
                scenarioPicker.pickerStyle(.segmented)
            }
            if preview {
                Text("One week at your goal: \(goal.formatted()) kg. Width changes uniformly.")
                    .font(.subheadline)
            }
        } else {
            Text("Current · Log a weight and set a weekly weight goal to preview it.")
                .font(.subheadline)
        }
        Text("Illustrative only. The figure cannot predict your shape or body composition.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private var scenarioPicker: some View {
        Picker("Body scenario", selection: $preview) {
            Text("Current").tag(false)
            Text("Goal preview").tag(true)
        }
        .accessibilityIdentifier("anatomy.scenario")
    }

    @ViewBuilder private func measurements(_ snapshot: AnatomySnapshot) -> some View {
        if snapshot.readings.isEmpty {
            Text("Neutral proportions. No measurements recorded.").font(.caption)
        } else {
            if let fat = snapshot.readings.first(where: { $0.kind == .bodyFatPercent }) {
                Text(fat.tapeMethod == nil ? "Recorded body fat: \(fat.value.formatted())%" :
                    "Tape estimate: \(fat.value.formatted())% body fat")
            }
            DisclosureGroup("Measurement sources") {
                Text(
                    "Latest selected readings. Tape measurements adjust neutral proportions by up to 15%."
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
    }

    @ViewBuilder private func history(_ group: MuscleGroup) -> some View {
        let sessions = HistoricalAnalytics3DEngine.trainingSlices(range: range, input: input).reversed()
        if sessions.isEmpty {
            Text("No \(group.displayName) working sets in this range.").font(.subheadline)
        } else {
            DisclosureGroup("\(group.displayName) · \(sessions.count) workouts") {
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
