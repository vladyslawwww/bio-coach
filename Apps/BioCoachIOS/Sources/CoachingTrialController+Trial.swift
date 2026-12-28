import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension CoachingTrialController {
    func load() async {
        guard !hasLoaded, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let saved = try await repository.load()
            trial = saved?.coachingTrial
            goalConfiguration = saved?.goalConfiguration
            goalStrategyState = saved?.goalStrategyState
        } catch {
            message = "Trial status could not be loaded. Your training plan remains available."
        }
        hasLoaded = true
    }

    func start(from finding: CorrelationFinding) async {
        guard canStart else { return }
        let startedAt = Date()
        let reviewDate = Calendar.current.date(byAdding: .day, value: 7, to: startedAt) ?? startedAt
        let created = CoachingTrial(
            findingID: finding.id,
            rationale: "\(finding.triggerSummary): \(finding.outcomeSummary). "
                + "Based on \(finding.sampleSize) day pairs; other factors may matter.",
            change: finding.actionableNudge,
            successMeasure: "At review, look for at least a 10% reduction in the size "
                + "of this observed effect.",
            baselineEffect: finding.effectDelta,
            baselineSampleSize: finding.sampleSize,
            startedAt: startedAt,
            reviewDate: reviewDate
        )
        await save(created)
    }

    func update(findings: [CorrelationFinding]) {
        self.findings = findings
    }

    func review(using findings: [CorrelationFinding]) async {
        guard var current = trial, current.status == .active else { return }
        guard Date() >= current.reviewDate else {
            message = "Review is available on "
                + "\(current.reviewDate.formatted(date: .abbreviated, time: .omitted))."
            return
        }
        if let finding = findings.first(where: { $0.id == current.findingID }) {
            let improvement = abs(current.baselineEffect) - abs(finding.effectDelta)
            let requiredImprovement = abs(current.baselineEffect) * 0.10
            if improvement >= requiredImprovement {
                current.status = .kept
                current.reviewSummary = "The observed effect is smaller than baseline. "
                    + "The pattern is still observational, so keep the change only if it works for you."
            } else {
                current.status = .reverted
                current.reviewSummary = "The available pattern did not improve by the trial's measure. "
                    + "Revert the trial and keep your existing plan."
            }
        } else {
            current.status = .reverted
            current.reviewSummary = "Current evidence is insufficient to compare with the saved baseline. "
                + "Revert the trial and keep your existing plan."
        }
        await save(current)
    }

    func stop(revert: Bool) async {
        guard var current = trial, current.status == .active else { return }
        current.status = revert ? .reverted : .stopped
        current.reviewSummary = revert
            ? "Trial reverted. Existing goals and plan are unchanged."
            : "Trial stopped. Existing goals and plan are unchanged."
        await save(current)
    }

    func save(_ updated: CoachingTrial) async {
        do {
            try await repository.saveCoachingTrial(updated)
            trial = updated
            message = nil
        } catch {
            message = "Trial could not be saved. Your existing plan is unchanged."
        }
    }
}
