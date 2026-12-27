import BioCoachDomain
import SwiftUI

struct HealthMetricsView: View {
    let snapshot: DailyHealthSnapshot?
    let target: NutritionDailyTarget?
    let explanation: String?
    let isReviewed: Bool
    let onReview: () -> Void

    var body: some View {
        VStack(spacing: BioSpacing.sm) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: BioSpacing.sm),
                    GridItem(.flexible(), spacing: BioSpacing.sm),
                ],
                spacing: BioSpacing.sm
            ) {
                stepsTile
                sleepTile
                heartTile
                nutritionTile
            }
            Text(
                snapshot?.measuredActiveEnergyKcal.map { "\($0) kcal" } ?? "—"
            )
            .accessibilityHidden(true)
            .accessibilityIdentifier(AccessibilityID.healthEnergyMetric)
            nutritionEvidence
        }
        .frame(maxWidth: .infinity)
    }

    private var nutritionEvidence: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isReviewed, snapshot?.nutrition?.isComplete == true {
                if let nutrition = snapshot?.nutrition {
                    let caloriesTarget = target?.caloriesKcal ?? nutrition.targetCaloriesKcal
                    let proteinTarget = target?.proteinGrams ?? nutrition.targetProteinGrams
                    Text("Reviewed: \(nutrition.caloriesKcal)/\(caloriesTarget) kcal · " +
                        "\(Int(nutrition.proteinGrams.rounded()))/\(Int(proteinTarget.rounded())) g protein")
                        .accessibilityIdentifier(AccessibilityID.healthNutritionAdherence)
                }
            } else {
                Text(evidenceStatus)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.healthNutritionEvidence)
                if !isReviewed {
                    Button("Review today’s nutrition") { onReview() }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AccessibilityID.healthNutritionReview)
                }
            }
            if let explanation {
                Text(explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.healthNutritionFlexExplanation)
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var evidenceStatus: String {
        guard let nutrition = snapshot?.nutrition else {
            return "Nutrition evidence is incomplete. Fitatu data may still arrive."
        }
        if !nutrition.isComplete {
            let missing = NutritionField.allCases.filter { !nutrition.reportedFields.contains($0) }
                .map(\.displayName).joined(separator: ", ")
            return isReviewed
                ? "Reviewed with missing fields: \(missing). Adherence is unavailable."
                : "Incomplete Fitatu evidence: missing \(missing)."
        }
        return "Today is still in progress. Confirm when your nutrition log is complete."
    }

    private var stepsTile: some View {
        BioMetricTile(
            title: "Steps",
            value: snapshot?.measuredSteps.map { "\($0)" } ?? "No data",
            subtitle: "measured steps",
            systemImage: "figure.walk",
            accent: BioColor.longevity
        )
        .accessibilityIdentifier(AccessibilityID.healthStepsMetric)
    }

    private var sleepTile: some View {
        let value = snapshot?.sleep.map {
            String(format: "%.1fh", $0.durationHours)
        } ?? "No data"
        return BioMetricTile(
            title: "Sleep",
            value: value,
            subtitle: "last night",
            systemImage: "moon.zzz.fill",
            accent: BioColor.readiness
        )
        .accessibilityIdentifier(AccessibilityID.healthSleepMetric)
    }

    private var heartTile: some View {
        BioMetricTile(
            title: "Heart",
            value: formattedHeartText == "—" ? "No data" : formattedHeartText,
            subtitle: "rest & variability",
            systemImage: "heart.fill",
            accent: BioColor.physique
        )
        .accessibilityIdentifier(AccessibilityID.healthHeartMetric)
    }

    private var nutritionTile: some View {
        ZStack(alignment: .topTrailing) {
            BioMetricTile(
                title: "Fitatu",
                value: snapshot?.nutrition.map { "\($0.caloriesKcal) kcal" } ?? "No data",
                subtitle: snapshot?.nutrition?.source == .fitatuViaHealthKit
                    ? "Fitatu via HealthKit"
                    : "nutrition",
                systemImage: "fork.knife",
                accent: BioColor.consistency
            )
            .accessibilityIdentifier(AccessibilityID.healthNutritionMetric)
            if snapshot?.nutrition?.source == .fitatuViaHealthKit {
                Text("Fitatu via HealthKit")
                    .accessibilityHidden(true)
                    .accessibilityIdentifier(AccessibilityID.healthFitatuBadge)
            }
        }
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
}

private extension NutritionField {
    var displayName: String {
        switch self {
        case .calories: "calories"
        case .protein: "protein"
        case .carbohydrates: "carbs"
        case .fat: "fat"
        }
    }
}
