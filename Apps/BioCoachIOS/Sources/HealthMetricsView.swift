import BioCoachDomain
import SwiftUI

struct HealthMetricsView: View {
    let snapshot: DailyHealthSnapshot?
    var history: [DailyHealthSnapshot] = []
    let target: NutritionDailyTarget?
    let explanation: String?
    let isReviewed: Bool
    let onReview: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: BioSpacing.sm),
                GridItem(.flexible(), spacing: BioSpacing.sm),
            ]
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            LazyVGrid(columns: columns, spacing: BioSpacing.sm) {
                stepsTile
                sleepTile
                heartTile
                nutritionTile
            }
            activeEnergyBar
            nutritionEvidenceCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var activeEnergyBar: some View {
        HStack(spacing: BioSpacing.sm) {
            Image(systemName: "flame.fill")
                .font(.caption.weight(.semibold))
                .bioIconBadge(color: BioColor.physique, size: 28)
            Text("Active energy")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(snapshot?.measuredActiveEnergyKcal.map { "\($0) kcal" } ?? "No data")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, BioSpacing.md)
        .padding(.vertical, BioSpacing.sm)
        .bioCardChrome(radius: BioRadius.chip)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.healthEnergyMetric)
    }

    private var stepsTile: some View {
        BioMetricTile(
            title: "Steps",
            value: snapshot?.measuredSteps.map { "\($0)" } ?? "No data",
            subtitle: "measured steps",
            systemImage: "figure.walk",
            accent: BioColor.longevity,
            sparkline: sparklineSeries { $0.measuredSteps.map(Double.init) }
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
            accent: BioColor.readiness,
            sparkline: sparklineSeries { $0.sleep?.durationHours }
        )
        .accessibilityIdentifier(AccessibilityID.healthSleepMetric)
    }

    private var heartTile: some View {
        let hrvSeries = sparklineSeries { $0.hrvMilliseconds }
        let heartSparkline = hrvSeries.count >= 2
            ? hrvSeries
            : sparklineSeries { $0.restingHeartRateBpm }
        return BioMetricTile(
            title: "Heart",
            value: formattedHeartText == "—" ? "No data" : formattedHeartText,
            subtitle: "rest & variability",
            systemImage: "heart.fill",
            accent: BioColor.physique,
            sparkline: heartSparkline
        )
        .accessibilityIdentifier(AccessibilityID.healthHeartMetric)
    }

    private var nutritionTile: some View {
        BioMetricTile(
            title: "Nutrition",
            value: snapshot?.nutrition.map { "\($0.caloriesKcal) kcal" } ?? "No data",
            subtitle: nutritionMacroSummary,
            systemImage: "fork.knife",
            accent: BioColor.consistency,
            sparkline: sparklineSeries { $0.nutrition.map { Double($0.caloriesKcal) } }
        )
        .accessibilityIdentifier(AccessibilityID.healthNutritionMetric)
    }
}
