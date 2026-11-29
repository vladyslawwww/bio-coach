import BioCoachDomain
import SwiftUI

struct HealthMetricsView: View {
    let snapshot: DailyHealthSnapshot?

    var body: some View {
        VStack(spacing: 12) {
            stepsRow
            energyRow
            sleepRow
            heartRow
            nutritionRow
        }
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var stepsRow: some View {
        HStack {
            Text("Steps").foregroundStyle(.secondary)
            Spacer()
            Text("\(snapshot?.steps ?? 0) steps")
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthStepsMetric)
        }
        .font(.subheadline)
    }

    private var energyRow: some View {
        HStack {
            Text("Active Energy").foregroundStyle(.secondary)
            Spacer()
            Text("\(snapshot?.activeEnergyKcal ?? 0) kcal")
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthEnergyMetric)
        }
        .font(.subheadline)
    }

    private var sleepRow: some View {
        HStack {
            Text("Sleep").foregroundStyle(.secondary)
            Spacer()
            Text(String(format: "%.1fh sleep", snapshot?.sleep?.durationHours ?? 0.0))
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthSleepMetric)
        }
        .font(.subheadline)
    }

    private var heartRow: some View {
        HStack {
            Text("Heart").foregroundStyle(.secondary)
            Spacer()
            Text(String(
                format: "%.0f bpm RHR • %.0f ms HRV",
                snapshot?.restingHeartRateBpm ?? 0.0,
                snapshot?.hrvMilliseconds ?? 0.0
            ))
            .bold()
            .accessibilityIdentifier(AccessibilityID.healthHeartMetric)
        }
        .font(.subheadline)
    }

    private var nutritionRow: some View {
        HStack {
            Text("Nutrition").foregroundStyle(.secondary)
            Spacer()
            if snapshot?.nutrition?.source == .fitatuViaHealthKit {
                Text("Fitatu via HealthKit")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.tint.opacity(0.2), in: Capsule())
                    .accessibilityIdentifier(AccessibilityID.healthFitatuBadge)
            }
            let kcal = snapshot?.nutrition?.caloriesKcal ?? 0
            let protein = Int(snapshot?.nutrition?.proteinGrams ?? 0)
            Text("\(kcal) kcal • \(protein)g P")
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthNutritionMetric)
        }
        .font(.subheadline)
    }
}
