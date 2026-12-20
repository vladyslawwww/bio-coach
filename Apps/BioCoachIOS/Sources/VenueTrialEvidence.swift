import BioCoachDomain
import SwiftUI

struct VenueTrialEvidence: View {
    let venue: TrainingVenueProfile
    let membershipID: String?

    var body: some View {
        if
            let membershipID,
            let evidence = venue.membershipEvidenceByMembershipID?[membershipID],
            let source = evidence.last
        {
            Link("Membership evidence", destination: source.sourceURL)
                .font(.caption)
        }
    }
}
