import BioCoachDomain
import SwiftUI

extension AccessibilityID {
    static let trainingTitle = "biocoach.training.title"
    static let trainingStartButton = "biocoach.training.startButton"
    static let trainingStartMVSButton = "biocoach.training.startMVSButton"
    static let trainingExerciseField = "biocoach.training.exerciseField"
    static let trainingLoadStepper = "biocoach.training.loadStepper"
    static let trainingRepsStepper = "biocoach.training.repsStepper"
    static let trainingRIRStepper = "biocoach.training.rirStepper"
    static let trainingMMCStepper = "biocoach.training.mmcStepper"
    static let trainingTensionStepper = "biocoach.training.tensionStepper"
    static let trainingLogSetButton = "biocoach.training.logSetButton"
    static let trainingDiscardButton = "biocoach.training.discardButton"
    static let trainingSetRow = "biocoach.training.setRow"
    static let trainingEditSetButton = "biocoach.training.editSetButton"
    static let trainingDeleteSetButton = "biocoach.training.deleteSetButton"
    static let trainingUndoDeleteButton = "biocoach.training.undoDeleteButton"
    static let trainingFinishButton = "biocoach.training.finishButton"
    static let trainingSorenessStepper = "biocoach.training.sorenessStepper"
    static let trainingEnergyStepper = "biocoach.training.energyStepper"
    static let trainingRecommendationCard = "biocoach.training.recommendationCard"
    static let trainingKeepSuggestionButton = "biocoach.training.keepSuggestionButton"
    static let trainingOverrideButton = "biocoach.training.overrideButton"
    static let trainingOverrideLoadStepper = "biocoach.training.overrideLoadStepper"
    static let trainingOverrideRepsStepper = "biocoach.training.overrideRepsStepper"
    static let trainingApplyOverrideButton = "biocoach.training.applyOverrideButton"
    static let trainingCancelOverrideButton = "biocoach.training.cancelOverrideButton"
    static let trainingHistoryCount = "biocoach.training.historyCount"
    static let trainingCostPerVisit = "biocoach.training.costPerVisit"
    static let trainingMonthlyFeeStepper = "biocoach.training.monthlyFeeStepper"
    static let trainingOfflineBanner = "biocoach.training.offlineBanner"
    static let trainingErrorBanner = "biocoach.training.errorBanner"
    static let trainingRetryButton = "biocoach.training.retryButton"
    static let trainingSessionSaved = "biocoach.training.sessionSaved"
}

/// Standalone strength training surface: quick start, set capture, history, and next-session target.
struct TrainingView: View {
    @StateObject private var store: TrainingSessionStore

    init() {
        _store = StateObject(wrappedValue: TrainingSessionStore(scenario: AppLaunchScenario.current()))
    }

    var body: some View {
        NavigationStack {
            Form {
                titleSection
                if store.mode == .error {
                    errorSection
                } else {
                    if store.mode == .offline {
                        offlineSection
                    }
                    if store.isActive {
                        TrainingSetEditor(store: store)
                        Section { RestTimerView() }
                        finishSection
                    } else {
                        if !store.isOverriding {
                            startSection
                        }
                        TrainingSummaryView(store: store)
                    }
                }
            }
            .navigationTitle("Training")
            .task { await store.loadHistory() }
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
            .accessibilityIdentifier(AccessibilityID.trainingStartButton)
            Button("Start 15-min MVS") {
                store.startWorkout(isMinimumViableSession: true)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
        }
    }

    @ViewBuilder
    private var finishSection: some View {
        if !store.sets.isEmpty {
            Section("Recovery check") {
                Stepper(value: $store.soreness, in: 1 ... 5) {
                    LabeledContent("Soreness") {
                        Text("\(store.soreness)/5")
                    }
                }
                .accessibilityIdentifier(AccessibilityID.trainingSorenessStepper)
                Stepper(value: $store.energy, in: 1 ... 5) {
                    LabeledContent("Energy") {
                        Text("\(store.energy)/5")
                    }
                }
                .accessibilityIdentifier(AccessibilityID.trainingEnergyStepper)
                Button {
                    Task { await store.finishWorkout() }
                } label: {
                    Text("Finish Workout")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.trainingFinishButton)
            }
        }
    }
}
