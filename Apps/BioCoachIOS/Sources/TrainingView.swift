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

    private var isBusy: Bool {
        store.state.isSaving || store.state.isLoading || hypertrophy.isPersisting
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
            .onChange(of: store.state.draft.isActive) { oldValue, newValue in
                if oldValue, !newValue, store.state.finishedSession == nil {
                    hypertrophy.clearActivePlannedSession()
                }
            }
            .onChange(of: store.state.finishedSession?.id) { _, id in
                guard id != nil, let finished = store.state.finishedSession else {
                    return
                }
                Task {
                    await hypertrophy.recordSessionBiofeedback(
                        session: finished,
                        history: store.state.history,
                        fallbackSoreness: store.state.soreness
                    )
                    onWorkoutSaved()
                }
            }
            .modifier(TrainingSheetsModifier(
                store: store,
                hypertrophy: hypertrophy,
                showMesoBuilder: $showMesoBuilder,
                showVolumeLandmarks: $showVolumeLandmarks,
                showExercisePicker: $showExercisePicker,
                showPlateCalculator: $showPlateCalculator
            ))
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
                    isBusy: isBusy,
                    onStartPlanned: { day in
                        hypertrophy.beginPlannedSession(day: day)
                        store.startPlannedWorkout(day: day, isMinimumViableSession: false)
                    },
                    onOpenBuilder: { showMesoBuilder = true },
                    onOpenVolume: { showVolumeLandmarks = true },
                    onAdvanceWeek: {
                        Task { _ = await hypertrophy.advanceWeek() }
                    }
                )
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
                hypertrophy.clearActivePlannedSession()
                store.startWorkout(isMinimumViableSession: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.trainingStartButton)
            Button("Start 15-min MVS") {
                startMVSWorkout()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
        }
    }

    private func startMVSWorkout() {
        if let plan = hypertrophy.mesocycle, !plan.isCompleted, let nextDay = plan.nextDay {
            let report = hypertrophy.weeklyReport(sessions: store.state.history)
            let remaining = Array(plan.days.dropFirst(plan.nextDayIndex))
            hypertrophy.beginPlannedSession(day: nextDay)
            store.startPlannedWorkout(
                day: nextDay,
                isMinimumViableSession: true,
                weeklyCompletedSets: report.effectiveSetsByMuscle,
                remainingDays: remaining
            )
        } else {
            hypertrophy.clearActivePlannedSession()
            store.startWorkout(isMinimumViableSession: true)
        }
    }
}
