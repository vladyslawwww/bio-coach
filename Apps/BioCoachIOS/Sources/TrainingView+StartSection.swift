import BioCoachDomain
import SwiftUI

extension TrainingView {
    var titleSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text("GYM FLOOR")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Text("Strength Training")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(AccessibilityID.trainingTitle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 4))
            .listRowBackground(Color.clear)
        }
    }

    var offlineSection: some View {
        Section {
            BioStatusBanner(
                message: "Offline mode. Logging and the deterministic next-session target still work.",
                systemImage: "wifi.slash",
                accent: BioColor.longevity
            )
            .accessibilityIdentifier(AccessibilityID.trainingOfflineBanner)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    var errorSection: some View {
        Section {
            BioSurfaceCard(tint: BioColor.physique) {
                Text("Training history could not load. Your logged sets stay on this device.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.trainingErrorBanner)
                Button("Retry") {
                    Task { await store.retry() }
                }
                .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.physique))
                .accessibilityIdentifier(AccessibilityID.trainingRetryButton)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    var startSection: some View {
        Section {
            BioHeroActionCard(
                eyebrow: "Choose your session",
                title: "Build strength or keep momentum",
                subtitle: "Full workout for depth. A 15-minute MVS for low-friction days.",
                artwork: .strengthSession
            ) {
                VStack(spacing: BioSpacing.sm) {
                    Button {
                        store.startWorkout(isMinimumViableSession: false)
                    } label: {
                        Label("Start Full Workout", systemImage: "play.fill")
                    }
                    .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingStartButton)

                    Button {
                        startMVSWorkout()
                    } label: {
                        Label("Start 15-min MVS", systemImage: "bolt.heart.fill")
                    }
                    .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.consistency))
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            TrainingVenueTrialView(store: store)
        }
    }

    var isBusy: Bool {
        store.state.pendingConcern != nil
            || store.state.concernDecision == .pause
            || store.state.concernDecision == .skip
            || store.state.isSaving
            || store.state.isLoading
            || hypertrophy.isPersisting
            || hypertrophy.pendingCompletion != nil
    }

    func startMVSWorkout() {
        guard !isBusy else { return }
        if let plan = hypertrophy.mesocycle, !plan.isCompleted, let nextDay = plan.nextDay {
            let report = hypertrophy.weeklyReport(sessions: store.state.history)
            let remaining = Array(plan.days.dropFirst(plan.nextDayIndex))
            store.startPlannedWorkout(
                day: nextDay,
                context: PlannedMesocycleSession(plan: plan, day: nextDay),
                isMinimumViableSession: true,
                weeklyCompletedSets: report.effectiveSetsByMuscle,
                remainingDays: remaining
            )
        } else {
            hypertrophy.clearSessionFeedback()
            store.startWorkout(isMinimumViableSession: true)
        }
    }
}
