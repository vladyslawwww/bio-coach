import BioCoachDomain
import SwiftUI

struct VenueMembershipLookupPanel: View {
    @Binding var venue: TrainingVenueProfile
    let memberships: [GymMembershipProfile]
    let onPersist: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Look up public access for each configured membership.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("Review the official source. Missing or conflicting claims stay uncertain.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(
                """
                Lookup reads the public HTTPS page and compares venue and membership names locally.
                It does not use cookies or health, calendar, or photo data.
                """
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            ForEach(memberships) { membership in
                VenueMembershipEvidenceEditor(
                    venue: $venue,
                    membership: membership,
                    onPersist: onPersist
                )
            }
        }
        .padding(.vertical, 6)
    }
}
