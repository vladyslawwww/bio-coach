import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CoachingTrialPanel: View {
    @ObservedObject var controller: CoachingTrialController
    var findings: [CorrelationFinding]?
    var showsWeeklyDetails = false
    var weekdayOverride: Int?

    var availableFindings: [CorrelationFinding] {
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
}
