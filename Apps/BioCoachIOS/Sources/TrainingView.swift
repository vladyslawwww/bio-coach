import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Standalone strength training surface: quick start, set capture, history, and next-session target.
struct TrainingView: View {
    @StateObject var store: TrainingSessionStore
    @StateObject private var hypertrophy: HypertrophyStore
    @State private var showMesoBuilder = false
    @State private var showVolumeLandmarks = false
    @State private var showExercisePicker = false
    @State private var showPlateCalculator = false
    @State private var exerciseEditorRoute: TrainingExerciseEditorRoute?
    @Environment(\.scenePhase) private var scenePhase
    private let starterRecommendation: TrainingRecommendation?
    private let onWorkoutSaved: () -> Void

    init(
        store: TrainingSessionStore? = nil,
        starterRecommendation: TrainingRecommendation? = nil,
        onWorkoutSaved: @escaping () -> Void = {}
    ) {
        self.onWorkoutSaved = onWorkoutSaved
        self.starterRecommendation = starterRecommendation
        _hypertrophy =
            StateObject(wrappedValue: HypertrophyStore(scenario: AppLaunchScenario.current() ?? .empty))
        _store = StateObject(wrappedValue: store ?? Self.standaloneStore())
    }

    private static func standaloneStore() -> TrainingSessionStore {
        let scenario = AppLaunchScenario.current() ?? .empty
        return TrainingSessionStore(
            scenario: scenario,
            demoVerifier: TrainingSessionStore.defaultDemoVerifier(for: scenario)
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                titleSection
                contentSections
            }
            .navigationTitle("Training")
            .sheet(item: $exerciseEditorRoute) { route in
                TrainingExerciseEditorView(
                    store: store,
                    stimulus: route.stimulus,
                    availableEquipment: route.availableEquipment,
                    existing: route.existing
                )
            }
            .task {
                await hypertrophy.load()
                await store.loadHistory(starterRecommendation: starterRecommendation)
                if AppLaunchScenario.current() == nil {
                    await store.refreshVenuePublicEvidence()
                }
            }
            .onReceive(NotificationCenter.default
                .publisher(for: .bioCoachRecoveryReminderSettingsChanged))
            { _ in
                Task { await store.refreshRecommendation() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await store.refreshRecommendation() }
            }
            .onReceive(NotificationCenter.default
                .publisher(for: UIApplication.significantTimeChangeNotification))
            { _ in
                Task { await store.refreshRecommendation() }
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
                onOpenPlateCalculator: { showPlateCalculator = true },
                exerciseEditorRoute: $exerciseEditorRoute
            )
            Section {
                RestTimerView(
                    timer: store.state.restTimer,
                    start: { store.startRestTimer(duration: 90) },
                    skip: { store.skipRestTimer() }
                )
            }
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

    private var isBusy: Bool {
        store.state.pendingConcern != nil || store.state.concernDecision == .pause || store.state
            .concernDecision == .skip || store.state.isSaving || store.state.isLoading || hypertrophy
            .isPersisting
    }

    func startMVSWorkout() {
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
