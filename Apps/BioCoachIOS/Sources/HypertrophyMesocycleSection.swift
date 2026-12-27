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
        Section {
            BioSurfaceCard(tint: BioColor.readiness) {
                headerRow
                if let error = hypertrophy.persistenceError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(BioColor.physique)
                    if hypertrophy.pendingCompletion != nil {
                        Button("Retry saving session progress") {
                            Task { await hypertrophy.retryPendingCompletion() }
                        }
                        .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.physique))
                        .disabled(isBusy)
                    }
                }
                if let plan = hypertrophy.mesocycle {
                    activePlanContent(plan)
                } else {
                    emptyPlanContent
                }
                if hypertrophy.earlyDeloadRecommended {
                    BioStatusBanner(
                        message: "Fatigue or MRV threshold reached. Early deload recommended.",
                        systemImage: "exclamationmark.triangle.fill",
                        accent: BioColor.consistency
                    )
                }
                if !hypertrophy.latestAdjustments.isEmpty {
                    adjustmentsCallout
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private var headerRow: some View {
        HStack(spacing: BioSpacing.sm) {
            Image(systemName: "chart.bar.doc.horizontal.fill")
                .font(.subheadline.weight(.semibold))
                .bioIconBadge(color: BioColor.readiness, size: 32)
            Text("HYPERTROPHY BLOCK")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(BioColor.readiness)
            Spacer()
            if let plan = hypertrophy.mesocycle {
                weekBadgeView(plan)
            }
        }
    }
}
