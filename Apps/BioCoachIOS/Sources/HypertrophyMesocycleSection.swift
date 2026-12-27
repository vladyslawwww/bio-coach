import BioCoachDomain
import SwiftUI

/// Mesocycle status card, planned-session launch, and RP autoregulation callouts on TrainingView.
struct HypertrophyMesocycleSection: View {
    @ObservedObject var hypertrophy: HypertrophyStore
    let isBusy: Bool
    let onStartPlanned: (MesocycleDay) -> Void
    let onOpenBuilder: () -> Void
    let onOpenVolume: () -> Void
    let onAdvanceWeek: () -> Void

    var body: some View {
        Section("Hypertrophy block") {
            if let error = hypertrophy.persistenceError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let plan = hypertrophy.mesocycle {
                activePlanCard(plan)
            } else {
                emptyPlanCard
            }
            if hypertrophy.earlyDeloadRecommended {
                Text("Fatigue or MRV threshold reached across this microcycle. Early deload recommended.")
                    .font(.caption.bold())
                    .foregroundStyle(.orange)
            }
            if !hypertrophy.latestAdjustments.isEmpty {
                adjustmentsCallout
            }
        }
    }

    private var emptyPlanCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Build a 4-8 week mesocycle with MEV-MRV volume landmarks and RIR waves.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingMesoCard)
            HStack(spacing: 12) {
                Button("Build Mesocycle", action: onOpenBuilder)
                    .buttonStyle(.borderedProminent)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingMesoBuilderButton)
                Button("Volume Landmarks", action: onOpenVolume)
                    .buttonStyle(.bordered)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingVolumeLandmarksButton)
            }
        }
    }

    private func activePlanCard(_ plan: MesocyclePlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(plan.name)
                    .font(.headline)
                    .accessibilityIdentifier(AccessibilityID.trainingMesoCard)
                Spacer()
                Text(weekBadge(plan))
                    .font(.caption.bold())
                    .foregroundStyle(plan.isDeloadWeek || plan.isCompleted ? Color.orange : Color.accentColor)
            }
            if plan.isCompleted {
                Text("Mesocycle finished. Review volume landmarks and start your next block.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let nextDay = plan.nextDay {
                Text("Next: \(nextDay.title) (\(nextDay.slots.count) lifts, \(nextDay.totalTargetSets) sets)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Start Planned Session") {
                    onStartPlanned(nextDay)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.trainingStartPlannedButton)
            }
            HStack(spacing: 10) {
                if !plan.isCompleted {
                    Button(hypertrophy.earlyDeloadRecommended ? "Deload" : "Next Wk", action: onAdvanceWeek)
                        .buttonStyle(.bordered)
                        .disabled(isBusy)
                        .accessibilityIdentifier(AccessibilityID.trainingAdvanceWeekButton)
                }
                Button(plan.isCompleted ? "Next Block" : "Edit Block", action: onOpenBuilder)
                    .buttonStyle(.bordered)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingMesoBuilderButton)
                Button("Volume", action: onOpenVolume)
                    .buttonStyle(.bordered)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingVolumeLandmarksButton)
            }
        }
    }

    private var adjustmentsCallout: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Next-week autoregulation")
                .font(.caption.bold())
                .foregroundStyle(.tint)
            ForEach(hypertrophy.latestAdjustments, id: \.muscleGroup) { item in
                let deltaText = item.setDelta >= 0 ? "+\(item.setDelta)" : "\(item.setDelta)"
                Text("\(item.muscleGroup.displayName) (\(deltaText) sets): \(item.rationale)")
                    .font(.caption)
                    .foregroundStyle(
                        item.recommendsSwap || item.recommendsDeload ? Color.orange : Color.secondary
                    )
            }
        }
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
