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
            Text(nonZeroMetric(snapshot?.steps, suffix: "steps"))
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthStepsMetric)
        }
        .font(.subheadline)
    }

    private var energyRow: some View {
        HStack {
            Text("Active Energy").foregroundStyle(.secondary)
            Spacer()
            Text(nonZeroMetric(snapshot?.activeEnergyKcal, suffix: "kcal"))
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthEnergyMetric)
        }
        .font(.subheadline)
    }

    private var sleepRow: some View {
        HStack {
            Text("Sleep").foregroundStyle(.secondary)
            Spacer()
            Text(snapshot?.sleep.map { String(format: "%.1f h", $0.durationHours) } ?? "No data")
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthSleepMetric)
        }
        .font(.subheadline)
    }

    private var heartRow: some View {
        HStack {
            Text("Heart").foregroundStyle(.secondary)
            Spacer()
            Text(heartSummary)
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
            Text(nutritionSummary)
                .bold()
                .accessibilityIdentifier(AccessibilityID.healthNutritionMetric)
        }
        .font(.subheadline)
    }

    private var heartSummary: String {
        let parts = [
            snapshot?.restingHeartRateBpm.map { String(format: "%.0f bpm RHR", $0) },
            snapshot?.hrvMilliseconds.map { String(format: "%.0f ms HRV", $0) },
        ].compactMap(\.self)
        return parts.isEmpty ? "No data" : parts.joined(separator: " · ")
    }

    private var nutritionSummary: String {
        guard let nutrition = snapshot?.nutrition else { return "No data" }
        return "\(nutrition.caloriesKcal) kcal · " + String(
            format: "%.0f g P · %.0f g C · %.0f g F",
            nutrition.proteinGrams,
            nutrition.carbsGrams,
            nutrition.fatGrams
        )
    }

    private func nonZeroMetric(_ amount: Int?, suffix: String) -> String {
        guard let amount, amount > 0 else { return "No data" }
        return "\(amount) \(suffix)"
    }
}
