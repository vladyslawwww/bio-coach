import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct ImportedActivityMatchSection: View {
    let plans: [PlannedActivityBlock]
    let activities: [ImportedActivity]
    @Binding var matches: [ActivityMatch]

    var body: some View {
        Section("Imported activity matches") {
            Text("Imported activity matches")
                .accessibilityIdentifier("biocoach.calendar.activityMatch.title")
            if activities.isEmpty {
                Text("Apple Health activities that fit a plan will appear here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(matches) { match in
                if
                    let activity = activities.first(where: { $0.id == match.activityID }),
                    let index = matches.firstIndex(where: { $0.id == match.id })
                {
                    ImportedActivityMatchRow(
                        plans: plans,
                        activity: activity,
                        allMatches: matches,
                        match: $matches[index]
                    )
                }
            }
        }
    }
}

private struct ImportedActivityMatchRow: View {
    let plans: [PlannedActivityBlock]
    let activity: ImportedActivity
    let allMatches: [ActivityMatch]
    @Binding var match: ActivityMatch

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(activityLabel)
                .font(.subheadline)
            switch match.outcome {
            case let .matched(planID):
                planPicker(label: "Planned activity", selectedPlanID: planID, candidates: compatiblePlans)
            case let .needsReview(candidatePlanIDs, reason):
                Text(reviewText(reason))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("biocoach.calendar.activityMatch.review")
                if !candidatePlanIDs.isEmpty {
                    planPicker(
                        label: "Choose planned activity",
                        selectedPlanID: nil,
                        candidates: validCandidates(from: plans.filter { candidatePlanIDs.contains($0.id) })
                    )
                }
            case .unmatched:
                Text("No matching plan found.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if match.wasCorrected {
                Text("Match corrected · source preserved: Apple Health")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("biocoach.calendar.activityMatch.corrected")
            }
        }
    }

    private var activityLabel: String {
        "Apple Health · \(activity.activityKind.displayName) · "
            + activity.startedAt.formatted(.dateTime.month().day().hour().minute())
    }

    private var compatiblePlans: [PlannedActivityBlock] {
        validCandidates(from: plans)
    }

    private func validCandidates(from sourcePlans: [PlannedActivityBlock]) -> [PlannedActivityBlock] {
        let matcher = PlannedActivityMatcher()
        return sourcePlans.filter { plan in
            if case let .matched(currentID) = match.outcome, currentID == plan.id {
                return true
            }
            guard !isCreditedElsewhere(plan.id) else { return false }
            return matcher.correct(match, activity: activity, to: plan.id, among: plans) != nil
        }
    }

    private func planPicker(
        label: String,
        selectedPlanID: UUID?,
        candidates: [PlannedActivityBlock]
    ) -> some View {
        Picker(label, selection: selection(selected: selectedPlanID)) {
            if selectedPlanID == nil {
                Text("Choose a plan").tag(UUID?.none)
            }
            ForEach(candidates) { plan in
                Text(
                    "\(plan.activityKind.displayName) · \(plan.startDate, format: .dateTime.hour().minute())"
                )
                .tag(Optional(plan.id))
            }
        }
        .accessibilityIdentifier("biocoach.calendar.activityMatch.select")
    }

    private func selection(selected: UUID?) -> Binding<UUID?> {
        Binding(
            get: {
                guard case let .matched(planID) = match.outcome else { return selected }
                return planID
            },
            set: { applyCorrection(to: $0) }
        )
    }

    private func applyCorrection(to planID: UUID?) {
        guard
            let planID,
            !isCreditedElsewhere(planID),
            let corrected = PlannedActivityMatcher().correct(
                match,
                activity: activity,
                to: planID,
                among: plans
            )
        else { return }
        match = corrected
    }

    private func isCreditedElsewhere(_ planID: UUID) -> Bool {
        allMatches.contains { other in
            other.id != match.id && other.outcome == .matched(planID: planID)
        }
    }

    private func reviewText(_ reason: ActivityMatchOutcome.ReviewReason) -> String {
        switch reason {
        case .ambiguousPlan: "More than one plan could match. Choose the right plan."
        case .liftingNeedsSetDetail:
            "Health cannot confirm prescribed lifting without set detail. "
                + "Review the match."
        case .alreadyCredited:
            "This activity may already be credited to another plan. "
                + "Review before matching."
        }
    }
}

private extension PlannedActivityKind {
    var displayName: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        case .custom: "Custom commitment"
        }
    }
}
