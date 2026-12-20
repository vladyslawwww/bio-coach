import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Standalone strength training surface: quick start, set capture, history, and next-session target.
struct TrainingView: View {
    @StateObject private var store: TrainingSessionStore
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
        _store = StateObject(wrappedValue: store ?? TrainingSessionStore(
            scenario: AppLaunchScenario.current() ?? .empty
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                titleSection
                contentSections
            }
            .navigationTitle("Training")
            .task {
                await store.loadHistory(starterRecommendation: starterRecommendation)
                // FAC-47: research configured official public venue sources proactively; no per-call prompt.
                await store.refreshVenuePublicEvidence()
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
            TrainingWorkoutEditorView(store: store)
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
                store.startWorkout(isMinimumViableSession: true)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(
                store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil
                    || store.state.concernDecision == .pause || store.state.concernDecision == .skip
            )
            .accessibilityIdentifier(AccessibilityID.trainingStartMVSButton)
            if let trialVenue = store.state.venuePreferences.optionalTrialVenue(
                afterCompletedSessions: store.state.history.count
            ) {
                let trialRecommendation: TrainingRecommendation? = if
                    store.state.venuePreferences.adaptsToVenueEquipment,
                    let equipment = trialVenue.equipmentCategory
                {
                    TrainingCoveragePlanner.plan(
                        equipment: equipment,
                        availableMinutes: 30,
                        history: store.state.history,
                        feedback: store.state.feedback
                    ).first?.recommendation
                } else {
                    nil
                }
                let eligibilityIsUncertain = trialVenue.eligibilityByMembershipID[
                    store.state.venuePreferences.defaultMembershipID ?? ""
                ] == .uncertain
                Button("Try \(trialVenue.name)") {
                    store.startWorkout(
                        isMinimumViableSession: false,
                        venueID: trialVenue.id,
                        recommendation: trialRecommendation
                    )
                }
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving || store.state.isLoading)
                .accessibilityIdentifier(AccessibilityID.trainingTrialVenueButton)
                Text(eligibilityIsUncertain
                    ? "Eligibility is uncertain; confirm coverage before counting this visit."
                    : "Optional venue trial. Your usual venue stays the default.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VenueTrialEvidence(
                    venue: trialVenue,
                    membershipID: store.state.venuePreferences.defaultMembershipID
                )
            }
            if let notice = store.venuePublicEvidenceNotice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.trainingVenuePublicEvidenceFallback)
            }
        }
    }
}
