import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Standalone strength training surface: quick start, set capture, history, and next-session target.
struct TrainingView: View {
    @StateObject private var store: TrainingSessionStore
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
            .onChange(of: store.state.finishedSession?.id) { _, id in
                if id != nil {
                    onWorkoutSaved()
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
            TrainingWorkoutEditorView(store: store, exerciseEditorRoute: $exerciseEditorRoute)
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
                    .disabled(
                        store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil
                            || store.state.concernDecision == .pause || store.state.concernDecision == .skip
                    )
                    .accessibilityIdentifier(AccessibilityID.trainingStartButton)
                    Button("Start 15-min MVS") {
                        store.startWorkout(isMinimumViableSession: true)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                    .disabled(
                        store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil
                            || store.state.concernDecision == .pause || store.state.concernDecision == .skip
                    )
                    .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
                }
            }
            TrainingVenueTrialView(store: store)
        }
    }
}
