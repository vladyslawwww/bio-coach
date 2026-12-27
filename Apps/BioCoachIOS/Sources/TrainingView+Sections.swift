import BioCoachDomain
import SwiftUI

extension TrainingView {
    var titleSection: some View {
        Section {
            Text("Strength Training")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.trainingTitle)
        }
    }

    var offlineSection: some View {
        Section {
            Text("Offline mode. Logging and the deterministic next-session target still work.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingOfflineBanner)
        }
    }

    var errorSection: some View {
        Section {
            Text("Training history could not load. Your logged sets stay on this device.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingErrorBanner)
            Button("Retry") {
                Task { await store.retry() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.trainingRetryButton)
        }
    }

    var startSection: some View {
        Section {
            Text("Start full or keep momentum with a 15-minute Minimum Viable Session.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Start Workout") {
                store.startWorkout(isMinimumViableSession: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(
                store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil
                    || store.state.concernDecision == .pause || store.state.concernDecision == .skip
            )
            .accessibilityIdentifier(AccessibilityID.trainingStartButton)
            Button("Start 15-min MVS") {
                startMVSWorkout()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(
                store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil
                    || store.state.concernDecision == .pause || store.state.concernDecision == .skip
            )
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
            TrainingVenueTrialView(store: store)
        }
    }
}
