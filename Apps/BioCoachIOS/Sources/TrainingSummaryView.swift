import BioCoachDomain
import SwiftUI

/// Next-session recommendation, override controls, and workout history for the training screen.
struct TrainingSummaryView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        if store.state.isOverriding {
            overrideSection
        } else if let recommendation = store.state.recommendation {
            recommendationSection(recommendation)
        }
        TrainingHistoryView(store: store)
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
                .disabled(store.state.isSaving || store.state.isLoading)
                .accessibilityIdentifier(AccessibilityID.trainingKeepSuggestionButton)
                Button("Override") {
                    store.beginOverride()
                }
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving || store.state.isLoading)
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

    private func targetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "your baseline load"
        return "\(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
