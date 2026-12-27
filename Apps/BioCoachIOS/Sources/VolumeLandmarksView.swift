import BioCoachAnalytics
import BioCoachDomain
import Charts
import SwiftUI

/// Weekly muscle group direct + fractional volume chart against MV, MEV, MAV, and MRV landmarks.
struct VolumeLandmarksView: View {
    let report: HypertrophyWeeklyReport
    let onDone: () -> Void

    private var displayedMuscles: [MuscleVolumeSummary] {
        let active = report.muscles.filter { $0.effectiveSets > 0 }
        return active.isEmpty ? Array(report.muscles.prefix(8)) : active
    }

    var body: some View {
        NavigationStack {
            List {
                chartSection
                summarySection
            }
            .navigationTitle("Volume Landmarks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                        .accessibilityIdentifier(AccessibilityID.trainingVolumeDoneButton)
                }
            }
        }
    }

    private var chartSection: some View {
        Section("Trailing 7-day effective sets") {
            Chart(displayedMuscles) { item in
                BarMark(
                    x: .value("Muscle", item.muscleGroup.displayName),
                    y: .value("Sets", item.effectiveSets)
                )
                .foregroundStyle(color(for: item.zone))
                RuleMark(y: .value("MEV", Double(item.landmarks.mev)))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
            }
            .frame(height: 190)
            Text("Total hard sets (<=4 RIR): \(report.totalHardSets). Indirect work counts at 0.5x.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var summarySection: some View {
        Section("Per-muscle MV / MEV / MAV / MRV") {
            ForEach(report.muscles) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.muscleGroup.displayName)
                            .font(.headline)
                        Text(landmarkCaption(item.landmarks))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(item.effectiveSets, specifier: "%.1f") sets")
                            .font(.subheadline.bold())
                        Text(item.zone.displayName)
                            .font(.caption2.bold())
                            .foregroundStyle(color(for: item.zone))
                    }
                }
            }
        }
    }

    private func landmarkCaption(_ lm: VolumeLandmarks) -> String {
        "MV \(lm.mv) · MEV \(lm.mev) · MAV \(lm.mavLow)-\(lm.mavHigh) · MRV \(lm.mrv)"
    }

    private func color(for zone: VolumeZone) -> Color {
        switch zone {
        case .belowMV, .maintenance: .orange
        case .productive: .green
        case .approachingMRV: .yellow
        case .exceedsMRV: .red
        }
    }
}
