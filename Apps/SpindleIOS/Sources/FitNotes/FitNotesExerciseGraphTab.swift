import SpindleAnalytics
import SpindleDomain
import SwiftUI

enum FitNotesGraphMetric: String, CaseIterable, Identifiable {
    case estimated1RM = "One-rep max"
    case maxWeight = "Max Weight"
    case volume = "Volume"
    var id: String {
        rawValue
    }
}

/// Progress chart and all-time PR wall inside `FitNotesExerciseSheet`.
struct FitNotesExerciseGraphTab: View {
    let exerciseName: String
    let exerciseID: String?
    let sessions: [WorkoutSession]

    @State private var selectedDate: Date?
    @State private var metric: FitNotesGraphMetric = .estimated1RM

    private var records: [ExerciseSessionRecord] {
        ExerciseProgressAnalytics.history(
            forExerciseName: exerciseName,
            exerciseID: exerciseID,
            in: sessions
        )
    }

    private var selectedRecord: ExerciseSessionRecord? {
        guard let selectedDate else { return records.last }
        return records
            .min {
                abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
            }
    }

    private var prs: ExerciseAllTimePRs {
        ExerciseProgressAnalytics.personalRecords(
            forExerciseName: exerciseName,
            exerciseID: exerciseID,
            in: sessions
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: SpindleSpacing.md) {
                prSummaryStrip
                Picker("Metric", selection: $metric) {
                    ForEach(FitNotesGraphMetric.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                chartCard
                if let selectedRecord {
                    FitNotesSetPerformanceCard(record: selectedRecord).id(selectedRecord.id)
                }
            }
            .padding(SpindleSpacing.md)
        }
    }

    private var prSummaryStrip: some View {
        HStack(spacing: SpindleSpacing.xs) {
            prTile(
                title: "Max weight",
                value: prs.maxWeightKg.map { "\(formatKg($0)) kg" } ?? "No data"
            )
            prTile(
                title: "One-rep max",
                value: prs.bestEstimated1RMKg.map {
                    "\($0.formatted(.number.precision(.fractionLength(0)))) kg"
                } ?? "No data"
            )
            prTile(
                title: "Best set",
                value: prs.maxSetVolumeKg.map {
                    "\($0.formatted(.number.precision(.fractionLength(0)))) kg"
                } ?? "No data"
            )
        }
    }

    private func prTile(title: String, value: String) -> some View {
        SpindleSurfaceCard {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SpindlePalette.inkMuted)
            Text(value)
                .font(SpindleType.display(.headline))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private var chartCard: some View {
        SpindleSurfaceCard {
            HStack {
                Text(metric.rawValue)
                    .font(.headline)
                Spacer()
                Text("\(records.count) session\(records.count == 1 ? "" : "s")")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            if records.isEmpty {
                Text("Log sets across sessions to plot your progress curve.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                FitNotesProgressChart(
                    exerciseName: exerciseName,
                    records: records,
                    metric: metric,
                    selectedRecord: selectedRecord,
                    selectedDate: $selectedDate
                )
            }
        }
    }

    private func formatKg(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
