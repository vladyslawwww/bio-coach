import BioCoachDomain
import SwiftUI

private struct VenueTrialEvidence: View {
    let venue: TrainingVenueProfile
    let membershipID: String?

    var body: some View {
        if
            let membershipID,
            let evidence = venue.membershipEvidenceByMembershipID?[membershipID],
            let source = evidence.last
        {
            let host = source.sourceURL.host ?? "Directory"
            Link("Membership source · \(host)", destination: source.sourceURL)
                .font(.caption)
        }
    }
}

struct TrainingVenueTrialView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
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
            let membershipID = store.state.venuePreferences.defaultMembershipID
            let eligibility = membershipID.map { trialVenue.eligibilityByMembershipID[$0] ?? .uncertain }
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
            Text(eligibility == .uncertain
                ? "Eligibility is uncertain; confirm coverage before counting this visit."
                : "Optional venue trial. Your usual venue stays the default.")
                .font(.caption)
                .foregroundStyle(.secondary)
            VenueTrialEvidence(
                venue: trialVenue,
                membershipID: membershipID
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
