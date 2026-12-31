import BioCoachAnalytics
import BioCoachDomain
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
            VStack(spacing: BioSpacing.sm) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.largeTitle)
                    .foregroundStyle(BioColor.inkMuted)
                Text("No history yet")
                    .font(.headline)
                Text("Log your first set in track to build history.")
                    .font(.footnote)
                    .foregroundStyle(BioColor.inkMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: BioSpacing.sm) {
                    ForEach(records) { record in
                        historyCard(record)
                    }
                }
                .padding(BioSpacing.md)
            }
        }
    }

    private func historyCard(_ record: ExerciseSessionRecord) -> some View {
        BioSurfaceCard {
            HStack {
                Text(record.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.headline)
                Spacer()
                Text("Vol \(record.totalVolumeKg.formatted(.number.precision(.fractionLength(0)))) kg")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BioColor.inkMuted)
            }
            ForEach(Array(record.sets.enumerated()), id: \.element.id) { index, set in
                HStack(spacing: BioSpacing.sm) {
                    Text(set.isWarmup ? "W" : "#\(index + 1)")
                        .font(.footnote.bold())
                        .foregroundStyle(BioColor.inkMuted)
                        .frame(width: 24, alignment: .leading)
                    let loadText = set.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
                    Text("\(loadText) kg × \(set.reps)")
                        .font(SpindleType.display(.subheadline))
                        .monospacedDigit()
                    if let note = set.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(BioColor.inkMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("Max \(Int(set.estimatedOneRepMaxKg.rounded())) kg")
                        .font(.footnote)
                        .foregroundStyle(BioColor.inkMuted)
                        .monospacedDigit()
                }
            }
        }
    }
}
