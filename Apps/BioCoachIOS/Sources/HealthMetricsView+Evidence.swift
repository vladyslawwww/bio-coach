import BioCoachDomain
import SwiftUI

extension HealthMetricsView {
    var nutritionEvidenceCard: some View {
        BioSurfaceCard(tint: BioColor.consistency, padding: BioSpacing.sm) {
            if snapshot?.nutrition?.source == .fitatuViaHealthKit {
                Label("Fitatu via HealthKit", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BioColor.longevity)
                    .accessibilityIdentifier(AccessibilityID.healthFitatuBadge)
            }
            if isReviewed, snapshot?.nutrition?.isComplete == true, let nutrition = snapshot?.nutrition {
                let caloriesTarget = target?.caloriesKcal ?? nutrition.targetCaloriesKcal
                let proteinTarget = target?.proteinGrams ?? nutrition.targetProteinGrams
                Text(
                    "Reviewed: \(nutrition.caloriesKcal)/\(caloriesTarget) kcal · "
                        + "\(Int(nutrition.proteinGrams.rounded()))/\(Int(proteinTarget.rounded())) g protein"
                )
                .font(.subheadline)
                .accessibilityIdentifier(AccessibilityID.healthNutritionAdherence)
            } else {
                Text(evidenceStatus)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.healthNutritionEvidence)
                if !isReviewed {
                    Button {
                        onReview()
                    } label: {
                        Label("Review today's nutrition", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.consistency))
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
    }

    var evidenceStatus: String {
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

    var nutritionMacroSummary: String {
        guard let nutrition = snapshot?.nutrition else { return "No macro log" }
        let protein = nutrition.reportedFields.contains(.protein)
            ? "\(Int(nutrition.proteinGrams.rounded()))g" : "—"
        let carbs = nutrition.reportedFields.contains(.carbohydrates)
            ? "\(Int(nutrition.carbsGrams.rounded()))g" : "—"
        let fat = nutrition.reportedFields.contains(.fat)
            ? "\(Int(nutrition.fatGrams.rounded()))g" : "—"
        return "P \(protein) · C \(carbs) · F \(fat)"
    }

    var formattedHeartText: String {
        let rhr = snapshot?.restingHeartRateBpm
        let hrv = snapshot?.hrvMilliseconds
        guard rhr != nil || hrv != nil else { return "—" }
        let rhrText = rhr.map { String(format: "%.0f bpm", $0) } ?? "— bpm"
        let hrvText = hrv.map { String(format: "%.0f ms", $0) } ?? "— ms"
        return "\(rhrText) · \(hrvText)"
    }

    func sparklineSeries(
        _ value: (DailyHealthSnapshot) -> Double?
    ) -> [BioSparklinePoint] {
        let recent = history.sorted { $0.day < $1.day }.suffix(7)
        return recent.compactMap(value).enumerated().map { idx, val in
            BioSparklinePoint(index: idx, value: val)
        }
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
