import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CoachingTrialPanel: View {
    @ObservedObject var controller: CoachingTrialController
    var findings: [CorrelationFinding]?
    var showsWeeklyDetails = false
    var weekdayOverride: Int?

    private var availableFindings: [CorrelationFinding] {
        findings ?? controller.findings
    }

    private var midweekReview: MidweekPatternReview {
        MidweekPatternReview(
            findings: availableFindings,
            weekday: weekdayOverride ?? Calendar.current.component(.weekday, from: Date())
        )
    }

    var body: some View {
        Group {
            if let finding = midweekReview.timelyFinding {
                Section("A timely pattern") {
                    Text(finding.triggerSummary).font(.headline)
                    Text(finding.outcomeSummary)
                    Text("Based on \(finding.sampleSize) day pairs. Other factors may matter.")
                        .foregroundStyle(.secondary)
                    if controller.trial?.status == .active {
                        Text("One trial is active. Your goals and training targets stay as planned.")
                    } else {
                        Button("Start a 7-day trial") { Task { await controller.start(from: finding) } }
                            .accessibilityIdentifier(AccessibilityID.startTrialButton)
                            .disabled(!controller.canStart)
                    }
                }
            }
            if !midweekReview.deferredFindings.isEmpty {
                if showsWeeklyDetails {
                    Section("For the weekly review") {
                        Text("These observations can wait for the weekly review.")
                            .foregroundStyle(.secondary)
                        ForEach(midweekReview.deferredFindings) { finding in
                            VStack(alignment: .leading) {
                                Text(finding.triggerSummary).font(.headline)
                                Text(finding.outcomeSummary)
                                Text("Based on \(finding.sampleSize) day pairs. Other factors may matter.")
                                    .foregroundStyle(.secondary)
                                Button("Start a 7-day trial") {
                                    Task { await controller.start(from: finding) }
                                }
                                .accessibilityIdentifier(AccessibilityID.startDeferredTrialButton)
                                .disabled(!controller.canStart)
                            }
                        }
                    }
                } else {
                    Section("Weekly review") {
                        Text(
                            "\(midweekReview.deferredFindings.count) other supported pattern(s) "
                                + "can wait for the weekly review."
                        )
                        .foregroundStyle(.secondary)
                    }
                }
            }
            trialSection
        }
        .task(id: availableFindings) {
            controller.update(findings: availableFindings)
            await controller.load()
        }
    }

    @ViewBuilder
    private var trialSection: some View {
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
