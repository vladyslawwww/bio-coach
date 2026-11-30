import BioCoachDomain
import SwiftUI

/// Next-session recommendation, override controls, and workout history for the training screen.
struct TrainingSummaryView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var equipmentOverride: TrainingEquipment?
    @State private var availableMinutes = 30

    var body: some View {
        TrainingConcernSection(store: store)
        if !hasBlockingConcernDecision {
            if !store.state.isOverriding {
                coverageSection
            }
            if store.state.isOverriding {
                overrideSection
            } else if let recommendation = store.state.recommendation {
                recommendationSection(recommendation)
            }
        }
        TrainingHistoryView(store: store)
    }

    private var hasBlockingConcernDecision: Bool {
        store.state.pendingConcern != nil
            || store.state.concernDecision == .pause
            || store.state.concernDecision == .skip
    }

    private var coverageSection: some View {
        let plan = TrainingCoveragePlanner.plan(
            equipment: equipmentOverride ?? configuredVenueEquipment,
            availableMinutes: availableMinutes,
            history: store.state.history,
            feedback: store.state.feedback
        )
        return Section("Balanced coverage") {
            Text(
                "Choose today's equipment and time. "
                    + "Each movement gets a target from your log and recovery check."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            Picker("Equipment", selection: equipmentBinding) {
                ForEach(TrainingEquipment.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingEquipmentPicker)
            Picker("Time", selection: $availableMinutes) {
                Text("15 min").tag(15)
                Text("30 min").tag(30)
                Text("45 min").tag(45)
            }
            .accessibilityIdentifier(AccessibilityID.trainingDurationPicker)
            ForEach(plan) { item in
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(groupTitle(item.group)) · \(item.recommendation.exerciseName)")
                        .font(.subheadline.weight(.semibold))
                    Text(targetSummary(item.recommendation.target))
                        .font(.footnote)
                    Text(item.recommendation.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(
                        store.state.recommendation?.exerciseName == item.recommendation.exerciseName
                            ? "Selected for next session" : "Use this prescription"
                    ) {
                        store.selectRecommendation(item.recommendation)
                    }
                    .disabled(store.state.isSaving || store.state.isLoading)
                    .accessibilityIdentifier(AccessibilityID.trainingUsePrescriptionButton)
                }
                .padding(.vertical, 4)
                .accessibilityIdentifier(AccessibilityID.trainingCoverageExercise)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingCoverageSection)
    }

    private var configuredVenueEquipment: TrainingEquipment {
        guard
            store.state.venuePreferences.adaptsToVenueEquipment,
            let defaultVenueID = store.state.venuePreferences.defaultVenueID,
            let venue = store.state.venuePreferences.venues.first(where: { $0.id == defaultVenueID })
        else {
            return .gym
        }
        return venue.equipmentCategory ?? .gym
    }

    private var equipmentBinding: Binding<TrainingEquipment> {
        Binding(
            get: { equipmentOverride ?? configuredVenueEquipment },
            set: { equipmentOverride = $0 }
        )
    }

    private func recommendationSection(_ recommendation: TrainingRecommendation) -> some View {
        Section("Next session") {
            VStack(alignment: .leading, spacing: 8) {
                Text(recommendation.exerciseName)
                    .font(.headline)
                Text(actionTitle(recommendation.action))
                    .font(.subheadline)
                    .foregroundStyle(.tint)
                Text(targetSummary(recommendation.target))
                    .font(.body)
                Text(recommendation.explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Based on \(recommendation.basedOnSessionCount) logged session(s).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                recommendationBadges(recommendation)
            }
            .accessibilityIdentifier(AccessibilityID.trainingRecommendationCard)
            HStack(spacing: 16) {
                Button("Keep Suggestion") {
                    Task { await store.keepSuggestion() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil)
                .accessibilityIdentifier(AccessibilityID.trainingKeepSuggestionButton)
                Button("Override") {
                    store.beginOverride()
                }
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving || store.state.isLoading || store.state.pendingConcern != nil)
                .accessibilityIdentifier(AccessibilityID.trainingOverrideButton)
            }
        }
    }

    @ViewBuilder
    private func recommendationBadges(_ recommendation: TrainingRecommendation) -> some View {
        if recommendation.isOverridden {
            Text("Custom target applied.")
                .font(.caption.bold())
                .foregroundStyle(.tint)
                .accessibilityIdentifier(AccessibilityID.trainingOverrideBadge)
        }
        if store.state.isSuggestionKept {
            Text("Kept. The next session will use this target.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingKeptBadge)
        }
    }

    private var overrideSection: some View {
        Section("Your target") {
            if let explanation = store.state.recommendation?.explanation {
                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Stepper(value: $store.state.overrideDraft.loadKg, in: 0 ... 400, step: 2.5) {
                LabeledContent("Load") {
                    Text("\(store.state.overrideDraft.loadKg, specifier: "%.1f") kg")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingOverrideLoadStepper)
            Stepper(value: $store.state.overrideDraft.reps, in: 1 ... 50) {
                LabeledContent("Reps") {
                    Text("\(store.state.overrideDraft.reps)")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingOverrideRepsStepper)
            Stepper(value: $store.state.overrideDraft.sets, in: 1 ... 10) {
                LabeledContent("Sets") {
                    Text("\(store.state.overrideDraft.sets)")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingOverrideSetsStepper)
            Button("Apply Override") {
                Task { await store.applyOverride() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.state.isSaving)
            .accessibilityIdentifier(AccessibilityID.trainingApplyOverrideButton)
            Button("Cancel", role: .cancel) {
                store.cancelOverride()
            }
            .disabled(store.state.isSaving)
            .accessibilityIdentifier(AccessibilityID.trainingCancelOverrideButton)
        }
    }

    private func actionTitle(_ action: TrainingProgressionAction) -> String {
        switch action {
        case .calibrate:
            "Calibrate"
        case .progressLoad:
            "Add load"
        case .addReps:
            "Add reps"
        case .holdLoad:
            "Hold steady"
        case .reduceVolume:
            "Reduce volume"
        case .deload:
            "Deload"
        }
    }

    private func groupTitle(_ group: TrainingCoverageGroup) -> String {
        switch group {
        case .lowerBody: "Legs"
        case .hipHinge: "Hips"
        case .push: "Push"
        case .pull: "Pull"
        case .trunk: "Core"
        }
    }

    private func targetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "your baseline load"
        return "\(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
