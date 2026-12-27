import SwiftUI

extension TrainingView {
    var startSection: some View {
        Section {
            BioHeroActionCard(
                eyebrow: "Choose your session",
                title: "Build strength or keep momentum",
                subtitle: "Full workout for depth. A 15-minute Minimum Viable Session for low-friction days.",
                artwork: .strengthSession
            ) {
                VStack(spacing: BioSpacing.sm) {
                    Button("Start Full Workout") {
                        store.startWorkout(isMinimumViableSession: false)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                    .disabled(startDisabled)
                    .accessibilityIdentifier(AccessibilityID.trainingStartButton)
                    Button("Start 15-min MVS") {
                        store.startWorkout(isMinimumViableSession: true)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                    .disabled(startDisabled)
                    .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
                }
            }
            TrainingVenueTrialView(store: store)
        }
    }

    private var startDisabled: Bool {
        store.state.isSaving
            || store.state.isLoading
            || store.state.pendingConcern != nil
            || store.state.concernDecision == .pause
            || store.state.concernDecision == .skip
    }
}
