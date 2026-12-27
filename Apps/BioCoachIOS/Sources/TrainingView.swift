import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Standalone strength training surface: mesocycle block, set capture, volume landmarks, and progression.
struct TrainingView: View {
    @StateObject private var store: TrainingSessionStore
    @StateObject private var hypertrophy: HypertrophyStore
    @State private var showMesoBuilder = false
    @State private var showVolumeLandmarks = false
    @State private var showExercisePicker = false
    @State private var showPlateCalculator = false
    private let onWorkoutSaved: () -> Void

    init(onWorkoutSaved: @escaping () -> Void = {}) {
        let scenario = AppLaunchScenario.current() ?? .empty
        self.onWorkoutSaved = onWorkoutSaved
        _store = StateObject(wrappedValue: TrainingSessionStore(scenario: scenario))
        _hypertrophy = StateObject(wrappedValue: HypertrophyStore(scenario: scenario))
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
                await hypertrophy.load()
            }
            .onChange(of: store.state.finishedSession?.id) { _, id in
                guard id != nil, let finished = store.state.finishedSession else {
                    return
                }
                Task {
                    await hypertrophy.recordSessionBiofeedback(
                        session: finished,
                        history: store.state.history,
                        soreness: store.state.soreness
                    )
                    onWorkoutSaved()
                }
            }
            .sheet(isPresented: $showMesoBuilder) { mesoBuilderSheet }
            .sheet(isPresented: $showVolumeLandmarks) { volumeSheet }
            .sheet(isPresented: $showExercisePicker) { exercisePickerSheet }
            .sheet(isPresented: $showPlateCalculator) { plateCalculatorSheet }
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
            TrainingWorkoutEditorView(
                store: store,
                hypertrophy: hypertrophy,
                onOpenExercisePicker: { showExercisePicker = true },
                onOpenPlateCalculator: { showPlateCalculator = true }
            )
            Section { RestTimerView() }
        } else {
            if !store.state.isOverriding {
                startSection
                HypertrophyMesocycleSection(
                    hypertrophy: hypertrophy,
                    isBusy: store.state.isSaving || store.state.isLoading,
                    onStartPlanned: { day in
                        store.startPlannedWorkout(day: day, isMinimumViableSession: false)
                    },
                    onOpenBuilder: { showMesoBuilder = true },
                    onOpenVolume: { showVolumeLandmarks = true },
                    onAdvanceWeek: {
                        Task { await hypertrophy.advanceWeek(sessions: store.state.history) }
                    }
                )
            }
            TrainingSummaryView(store: store)
        }
    }

    private var mesoBuilderSheet: some View {
        MesoBuilderSheet(
            existingPlan: hypertrophy.mesocycle,
            onSave: { template, weeks, focus in
                Task {
                    await hypertrophy.saveNewMesocycle(
                        template: template,
                        totalWeeks: weeks,
                        focusMuscle: focus
                    )
                    showMesoBuilder = false
                }
            },
            onClear: {
                Task {
                    await hypertrophy.clearMesocycle()
                    showMesoBuilder = false
                }
            },
            onCancel: { showMesoBuilder = false }
        )
    }

    private var volumeSheet: some View {
        VolumeLandmarksView(
            report: hypertrophy.weeklyReport(sessions: store.state.history),
            onDone: { showVolumeLandmarks = false }
        )
    }

    private var exercisePickerSheet: some View {
        ExercisePickerSheet(
            currentExerciseName: store.state.draft.exerciseName,
            jointPainFlagged: hypertrophy.jointPain >= 3,
            onSelect: { definition in
                store.selectCatalogExercise(definition)
                showExercisePicker = false
            },
            onCancel: { showExercisePicker = false }
        )
    }

    private var plateCalculatorSheet: some View {
        PlateCalculatorSheet(
            workingLoadKg: store.state.draft.loadKg,
            onDone: { showPlateCalculator = false }
        )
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
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingStartButton)
            Button("Start 15-min MVS") {
                if let nextDay = hypertrophy.mesocycle?.nextDay {
                    store.startPlannedWorkout(day: nextDay, isMinimumViableSession: true)
                } else {
                    store.startWorkout(isMinimumViableSession: true)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
        }
    }
}
