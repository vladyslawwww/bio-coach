import BioCoachDomain
import SwiftUI

extension HypertrophyMesocycleSection {
    func activePlanContent(_ plan: MesocyclePlan) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            Text(plan.name)
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.trainingMesoCard)
            if plan.isCompleted {
                Text("Mesocycle finished. Review volume landmarks and start your next block.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if let nextDay = plan.nextDay {
                Text(
                    "Next: \(nextDay.title) · \(nextDay.slots.count) lifts · \(nextDay.totalTargetSets) sets"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Button {
                    onStartPlanned(nextDay)
                } label: {
                    Label("Start Planned Session", systemImage: "play.fill")
                }
                .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.readiness))
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.trainingStartPlannedButton)
            }
            actionRow(for: plan)
        }
    }

    private func actionRow(for plan: MesocyclePlan) -> some View {
        HStack(spacing: BioSpacing.xs) {
            if !plan.isCompleted {
                Button(hypertrophy.earlyDeloadRecommended ? "Deload" : "Next Wk", action: onAdvanceWeek)
                    .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.consistency))
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingAdvanceWeekButton)
            }
            Button(plan.isCompleted ? "Next Block" : "Edit Block", action: onOpenBuilder)
                .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.readiness))
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.trainingMesoBuilderButton)
            Button("Volume", action: onOpenVolume)
                .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.strength))
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.trainingVolumeLandmarksButton)
        }
    }

    var emptyPlanContent: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            Text("Science-based mesocycle")
                .font(.headline)
            Text("Build a 4-8 week block with MEV-MRV volume landmarks and RIR waves.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingMesoCard)
            Button(action: onOpenBuilder) {
                Label("Build Mesocycle", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.readiness))
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.trainingMesoBuilderButton)
            Button(action: onOpenVolume) {
                Label("Volume Landmarks", systemImage: "chart.bar.xaxis")
            }
            .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.strength))
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.trainingVolumeLandmarksButton)
        }
    }

    var adjustmentsCallout: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Next-week autoregulation")
                .font(.caption.bold())
                .foregroundStyle(BioColor.readiness)
            ForEach(hypertrophy.latestAdjustments, id: \.muscleGroup) { item in
                let deltaText = item.setDelta >= 0 ? "+\(item.setDelta)" : "\(item.setDelta)"
                Text("\(item.muscleGroup.displayName) (\(deltaText) sets): \(item.rationale)")
                    .font(.caption)
                    .foregroundStyle(
                        item.recommendsSwap || item.recommendsDeload ? BioColor.consistency : .secondary
                    )
            }
        }
    }

    func weekBadgeView(_ plan: MesocyclePlan) -> some View {
        let color = plan.isDeloadWeek || plan.isCompleted ? BioColor.consistency : BioColor.readiness
        return Text(weekBadge(plan))
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    private func weekBadge(_ plan: MesocyclePlan) -> String {
        if plan.isCompleted {
            return "Block Complete"
        }
        if plan.isDeloadWeek {
            return "Deload · \(plan.targetRIR) RIR"
        }
        return "Wk \(plan.currentWeek)/\(plan.totalWeeks) · \(plan.targetRIR) RIR"
    }
}
