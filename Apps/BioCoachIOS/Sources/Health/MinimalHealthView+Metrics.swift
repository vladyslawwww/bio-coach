import BioCoachAnalytics
import SwiftUI

extension MinimalHealthView {
    var metricsGrid: some View {
        let column = GridItem(.flexible(), spacing: BioSpacing.sm)
        return LazyVGrid(
            columns: Array(repeating: column, count: typeSize.isAccessibilitySize ? 1 : 2),
            spacing: BioSpacing.sm
        ) {
            metric("steps", icon: "figure.walk") { onOpenAnalytics(.recovery) }
                .accessibilityIdentifier(AccessibilityID.healthStepsTile)
            metric("sleep", icon: "bed.double.fill") { onOpenAnalytics(.recovery) }
            metric("hrv", icon: "waveform.path.ecg") { onOpenAnalytics(.recovery) }
            metric("rhr", icon: "heart.fill") { onOpenAnalytics(.recovery) }
            metric("nutrition", icon: "fork.knife") { showNutritionSheet = true }
            metric("body", icon: "scalemass.fill") { showBodySheet = true }
                .accessibilityIdentifier(AccessibilityID.healthWeightTile)
            metric("activeEnergy", icon: "flame.fill") { onOpenAnalytics(.recovery) }
            waterTile
            stackTile
            metric("caffeine", icon: "cup.and.saucer.fill") { showCaffeineSheet = true }
                .accessibilityIdentifier(AccessibilityID.healthCaffeineCard)
        }
        .buttonStyle(.plain)
        .monospacedDigit()
    }

    @ViewBuilder
    private func metric(_ id: String, icon: String, action: @escaping () -> Void) -> some View {
        if let insight = motivation.metric(id: id) {
            Button(action: action) {
                BioSurfaceCard(padding: 12) {
                    HealthTileReading(
                        icon: icon,
                        title: insight.title,
                        value: insight.valueText,
                        subtitle: insight.subtitle,
                        direction: insight.directionality
                    )
                    HStack(spacing: 4) {
                        insight.band.statusLabel
                        Spacer(minLength: 0)
                        if let delta = insight.deltaText {
                            Text(id == "sleep" ? "\(delta) vs 7D" : delta).font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(height: footerHeight)
                }
            }
        }
    }

    private var waterTile: some View {
        BioSurfaceCard(padding: 12) {
            Button { showHydrationSheet = true } label: {
                HealthTileReading(
                    icon: "drop.fill",
                    title: "Hydration",
                    value: "\(wellness.todayEffectiveWaterMl()) mL",
                    subtitle: String(
                        format: "%.1f / %d bottles",
                        wellness.todayBottlesCompleted(),
                        wellness.todayBottleGoal
                    ),
                    direction: .targetRange
                )
            }
            Button {
                Task {
                    _ = await wellness.logOneBottle()
                    feedbackNotice = wellness.status
                }
            } label: {
                quickAction("+ 1 Bottle")
            }
            .accessibilityIdentifier(AccessibilityID.healthWaterQuickLog)
        }
    }

    private var stackTile: some View {
        let stack = wellness.snapshot.allSupplements
        let taken = wellness.todayTakenSupplementIDs().intersection(Set(stack.map(\.id))).count
        return BioSurfaceCard(padding: 12) {
            Button { showSupplementsSheet = true } label: {
                HealthTileReading(
                    icon: "pills.fill",
                    title: "Stack",
                    value: stack.isEmpty ? "Set up" : "\(taken) / \(stack.count)",
                    subtitle: stack.isEmpty ? "Supplements" : "Taken today",
                    direction: .targetRange
                )
            }
            Button {
                if stack.isEmpty {
                    showSupplementsSheet = true
                } else {
                    Task {
                        _ = await wellness.logAllDueSupplements()
                        feedbackNotice = wellness.status
                    }
                }
            } label: {
                quickAction(stack.isEmpty ? "Add Stack" : "Take Due")
            }
            .accessibilityIdentifier(AccessibilityID.healthSupplementQuickLog)
        }
    }

    private func quickAction(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: footerHeight)
            .background(BioColor.surfaceSunken, in: Capsule())
    }
}
