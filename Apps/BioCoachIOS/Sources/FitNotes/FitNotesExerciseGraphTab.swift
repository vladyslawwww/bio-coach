import BioCoachAnalytics
import BioCoachDomain
import Charts
import SwiftUI

enum FitNotesGraphMetric: String, CaseIterable, Identifiable {
    case estimated1RM = "Est. 1RM"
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
            VStack(spacing: BioSpacing.md) {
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
            .padding(BioSpacing.md)
        }
    }

    private var prSummaryStrip: some View {
        HStack(spacing: BioSpacing.xs) {
            prTile(
                title: "Max Weight",
                value: prs.maxWeightKg.map { "\(formatKg($0)) kg" } ?? "No data",
                accent: BioColor.strength
            )
            prTile(
                title: "Est. 1RM",
                value: prs.bestEstimated1RMKg.map {
                    "\($0.formatted(.number.precision(.fractionLength(0)))) kg"
                } ?? "No data",
                accent: BioColor.consistency
            )
            prTile(
                title: "Best Set",
                value: prs.maxSetVolumeKg.map {
                    "\($0.formatted(.number.precision(.fractionLength(0)))) kg"
                } ?? "No data",
                accent: BioColor.longevity
            )
        }
    }

    private func prTile(title: String, value: String, accent: Color) -> some View {
        BioSurfaceCard(tint: accent) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private var chartCard: some View {
        BioSurfaceCard(tint: BioColor.strength) {
            HStack {
                Text(metric.rawValue)
                    .font(.headline)
                Spacer()
                Text("\(records.count) session\(records.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if records.isEmpty {
                Text("Log sets across sessions to plot your progress curve.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                Chart {
                    if let selectedRecord {
                        RuleMark(x: .value("Selected session", selectedRecord.date))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(records) { record in
                        let yVal = metricValue(for: record)
                        AreaMark(
                            x: .value("Date", record.date),
                            y: .value(metric.rawValue, yVal)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [BioColor.strength.opacity(0.28), BioColor.strength.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Date", record.date),
                            y: .value(metric.rawValue, yVal)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(BioColor.strength)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        PointMark(
                            x: .value("Date", record.date),
                            y: .value(metric.rawValue, yVal)
                        )
                        .foregroundStyle(BioColor.strength)
                    }
                }
                .chartXSelection(value: $selectedDate)
                .frame(height: 200)
            }
        }
    }

    private func metricValue(for record: ExerciseSessionRecord) -> Double {
        switch metric {
        case .estimated1RM: record.bestEstimated1RMKg
        case .maxWeight: record.bestWeightKg
        case .volume: record.totalVolumeKg
        }
    }

    private func formatKg(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
