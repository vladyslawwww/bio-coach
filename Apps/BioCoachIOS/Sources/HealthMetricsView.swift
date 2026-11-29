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
        metricRow(label: "Steps", value: snapshot?.measuredSteps.map { "\($0) steps" } ?? "—")
            .accessibilityIdentifier(AccessibilityID.healthStepsMetric)
    }

    private var energyRow: some View {
        metricRow(
            label: "Active Energy",
            value: snapshot?.measuredActiveEnergyKcal.map { "\($0) kcal" } ?? "—"
        )
        .accessibilityIdentifier(AccessibilityID.healthEnergyMetric)
    }

    private var sleepRow: some View {
        let text = snapshot?.sleep.map { String(format: "%.1fh sleep", $0.durationHours) } ?? "—"
        return metricRow(label: "Sleep", value: text)
            .accessibilityIdentifier(AccessibilityID.healthSleepMetric)
    }

    private var heartRow: some View {
        metricRow(label: "Heart", value: formattedHeartText)
            .accessibilityIdentifier(AccessibilityID.healthHeartMetric)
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
            Text(formattedNutritionText)
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthNutritionMetric)
        }
        .font(.subheadline)
    }

    private var formattedHeartText: String {
        let rhr = snapshot?.restingHeartRateBpm
        let hrv = snapshot?.hrvMilliseconds
        guard rhr != nil || hrv != nil else {
            return "—"
        }
        let rhrText = rhr.map { String(format: "%.0f bpm RHR", $0) } ?? "— RHR"
        let hrvText = hrv.map { String(format: "%.0f ms HRV", $0) } ?? "— HRV"
        return "\(rhrText) • \(hrvText)"
    }

    private var formattedNutritionText: String {
        guard let nutrition = snapshot?.nutrition else {
            return "—"
        }
        let kcal = nutrition.caloriesKcal
        let protein = Int(nutrition.proteinGrams.rounded())
        let carbs = Int(nutrition.carbsGrams.rounded())
        let fat = Int(nutrition.fatGrams.rounded())
        return "\(kcal) kcal • \(protein)g P • \(carbs)g C • \(fat)g F"
    }

    private func metricRow(label: String, value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .bold()
        }
        .font(.subheadline)
    }
}
