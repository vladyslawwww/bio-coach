import BioCoachPersistence
import SwiftUI

/// Standalone strength training surface: quick start, set capture, history, and next-session target.
struct TrainingView: View {
    @StateObject private var store: TrainingSessionStore
    private let scenario: AppLaunchScenario

    init(scenario: AppLaunchScenario = AppLaunchScenario.current()) {
        self.scenario = scenario
        _store = StateObject(wrappedValue: TrainingSessionStore(scenario: scenario))
    }

    var body: some View {
        NavigationStack {
            Form {
                titleSection
                contentSections
            }
            .navigationTitle("Training")
            .task {
                await store.loadHistory()
                if
                    scenario == .trainingRestTimer,
                    !store.state.draft.isActive
                {
                    store.startWorkout(isMinimumViableSession: false)
                }
            }
        }
    }

    @ViewBuilder
    private var contentSections: some View {
        if store.state.mode == .error {
            errorSection
        } else {
            activeOrSummarySections
        }
    }

    @ViewBuilder
    private var activeOrSummarySections: some View {
        if store.state.mode == .offline {
            offlineSection
        }
        if store.state.draft.isActive {
            TrainingWorkoutEditorView(store: store)
        } else {
            if !store.state.isOverriding {
                startSection
            }
            TrainingSummaryView(store: store)
        }
    }

    private var titleSection: some View {
        Section {
            Text("Strength Training")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.trainingTitle)
        }
    }

    private var offlineSection: some View {
        Section {
            Text("Offline mode. Logging and the deterministic next-session target still work.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingOfflineBanner)
        }
    }

    private var errorSection: some View {
        Section {
            Text(
                store.state.errorMessage
                    ?? "Training history could not load. Your logged sets stay on this device."
            )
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

    private var startSection: some View {
        Section {
            Text("Start full or keep momentum with a 15-minute Minimum Viable Session.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Start Workout") {
                store.startWorkout(isMinimumViableSession: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingStartButton)
            Button("Start 15-min MVS") {
                store.startWorkout(isMinimumViableSession: true)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
        }
    }
}
