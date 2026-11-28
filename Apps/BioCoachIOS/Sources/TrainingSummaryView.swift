import BioCoachDomain
import SwiftUI

/// Next-session recommendation, override controls, and workout history for the training screen.
struct TrainingSummaryView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        if store.isOverriding {
            overrideSection
        } else if let recommendation = store.recommendation {
            recommendationSection(recommendation)
        }
        historySection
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
                if store.isSuggestionKept {
                    Text("Kept. The next session will use this target.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingRecommendationCard)
            HStack(spacing: 16) {
                Button("Keep Suggestion") {
                    store.keepSuggestion()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.trainingKeepSuggestionButton)
                Button("Override") {
                    store.beginOverride()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.trainingOverrideButton)
            }
        }
    }

    private var overrideSection: some View {
        Section("Your target") {
            Stepper(value: $store.overrideLoadKg, in: 0 ... 400, step: 2.5) {
                LabeledContent("Load") {
                    Text("\(store.overrideLoadKg, specifier: "%.1f") kg")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingOverrideLoadStepper)
            Stepper(value: $store.overrideReps, in: 1 ... 50) {
                LabeledContent("Reps") {
                    Text("\(store.overrideReps)")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingOverrideRepsStepper)
            Button("Apply Override") {
                store.applyOverride()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.trainingApplyOverrideButton)
            Button("Cancel", role: .cancel) {
                store.cancelOverride()
            }
            .accessibilityIdentifier(AccessibilityID.trainingCancelOverrideButton)
        }
    }

    @ViewBuilder
    private var historySection: some View {
        if !store.history.isEmpty {
            Section("History") {
                Text("\(store.history.count) sessions logged")
                    .accessibilityIdentifier(AccessibilityID.trainingHistoryCount)
                if let finished = store.finishedSession {
                    Text("Session saved: \(finished.sets.count) sets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(AccessibilityID.trainingSessionSaved)
                }
                Stepper(value: $store.monthlyFee, in: 0 ... 500, step: 10) {
                    LabeledContent("Gym monthly fee") {
                        Text(store.monthlyFee.formatted(.currency(code: store.currencyCode)))
                    }
                }
                .accessibilityIdentifier(AccessibilityID.trainingMonthlyFeeStepper)
                if let cost = store.gymROI.costPerVisit {
                    LabeledContent("Cost per visit") {
                        Text(cost.formatted(.currency(code: store.currencyCode)))
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingCostPerVisit)
                }
                ForEach(store.history.reversed()) { session in
                    historyRow(session)
                }
            }
        }
    }

    private func historyRow(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
            Text("\(session.sets.count) sets, \(session.isMinimumViableSession ? "MVS" : "full session")")
                .font(.caption)
                .foregroundStyle(.secondary)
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
