import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension CoachingTrialPanel {
    @ViewBuilder
    var trialSection: some View {
        if let trial = controller.trial {
            Section("Coaching trial") {
                Text(trial.rationale)
                LabeledContent("Trial", value: trial.change)
                Text(trial.successMeasure).foregroundStyle(.secondary)
                Text(
                    "Baseline effect: "
                        + "\(trial.baselineEffect.formatted(.number.precision(.fractionLength(2)))) units "
                        + "across \(trial.baselineSampleSize) day pairs. Review by "
                        + "\(trial.reviewDate.formatted(date: .abbreviated, time: .omitted))."
                )
                .font(.footnote)
                if let reviewSummary = trial.reviewSummary {
                    Text(reviewSummary)
                }
                if trial.status == .active {
                    if Date() >= trial.reviewDate {
                        Button("Review trial") {
                            Task { await controller.review(using: availableFindings) }
                        }
                        .accessibilityIdentifier(AccessibilityID.reviewTrialButton)
                    } else {
                        Text(
                            "Review opens on "
                                + "\(trial.reviewDate.formatted(date: .abbreviated, time: .omitted))."
                        )
                        .foregroundStyle(.secondary)
                    }
                    Button("Stop trial", role: .destructive) { Task { await controller.stop(revert: false) } }
                        .accessibilityIdentifier(AccessibilityID.stopTrialButton)
                    Button("Revert trial") { Task { await controller.stop(revert: true) } }
                        .accessibilityIdentifier(AccessibilityID.revertTrialButton)
                }
                if let message = controller.message {
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
    }
}
