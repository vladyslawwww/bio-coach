import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Chronological history tab inside `FitNotesExerciseSheet`.
struct FitNotesExerciseHistoryTab: View {
    let exerciseName: String
    let exerciseID: String?
    let sessions: [WorkoutSession]

    private var records: [ExerciseSessionRecord] {
        ExerciseProgressAnalytics.history(
            forExerciseName: exerciseName,
            exerciseID: exerciseID,
            in: sessions
        ).reversed()
    }

    var body: some View {
        if records.isEmpty {
            VStack(spacing: SpindleSpacing.sm) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.largeTitle)
                    .foregroundStyle(SpindlePalette.inkMuted)
                Text("No history yet")
                    .font(.headline)
                Text("Log your first set in track to build history.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: SpindleSpacing.sm) {
                    ForEach(records) { record in
                        historyCard(record)
                    }
                }
                .padding(SpindleSpacing.md)
            }
        }
    }

    private func historyCard(_ record: ExerciseSessionRecord) -> some View {
        SpindleSurfaceCard {
            HStack {
                Text(record.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.headline)
                Spacer()
                Text("Vol \(record.totalVolumeKg.formatted(.number.precision(.fractionLength(0)))) kg")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(Array(record.sets.enumerated()), id: \.element.id) { index, set in
                HStack(spacing: SpindleSpacing.sm) {
                    Text(set.isWarmup ? "W" : "#\(index + 1)")
                        .font(.footnote.bold())
                        .foregroundStyle(SpindlePalette.inkMuted)
                        .frame(width: 24, alignment: .leading)
                    let loadText = set.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
                    Text("\(loadText) kg × \(set.reps)")
                        .font(SpindleType.display(.subheadline))
                        .monospacedDigit()
                    if let note = set.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(SpindlePalette.inkMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("Max \(Int(set.estimatedOneRepMaxKg.rounded())) kg")
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                        .monospacedDigit()
                }
            }
        }
    }
}
