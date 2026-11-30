import BioCoachDomain
import SwiftUI

extension VenueMembershipEvidenceEditor {
    var savedEvidence: [VenueMembershipEvidence] {
        venue.membershipEvidenceByMembershipID?[membership.id] ?? []
    }

    var assessment: VenueMembershipEvidenceAssessment {
        venue.membershipEvidenceAssessment(for: membership.id)
    }

    var evidenceSummary: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Access: \(eligibilityLabel(assessment.eligibility))")
                .accessibilityIdentifier(AccessibilityID.trainingMembershipEligibilityResult)
            ForEach(savedEvidence.indices, id: \.self) { index in
                let item = savedEvidence[index]
                Link("Source: \(item.sourceURL.host ?? "Public source")", destination: item.sourceURL)
                    .accessibilityIdentifier(AccessibilityID.trainingMembershipEvidenceLink)
                Text(item.excerpt).font(.footnote).foregroundStyle(.secondary)
                Button("Remove source", role: .destructive) {
                    venue.removeMembershipEvidence(membershipID: membership.id, at: index)
                    onPersist()
                }
                .accessibilityIdentifier(AccessibilityID.trainingRemoveMembershipEvidenceButton)
            }
        }
    }

    @ViewBuilder
    var bookingHandoffSection: some View {
        if let url = assessment.trustedBookingURL {
            Picker("Activity", selection: activityID) {
                ForEach(activityOptions, id: \.id) { option in
                    Text(option.title).tag(option.id)
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingBookingActivityPicker)
            if let handoff = currentHandoff {
                Link("Open reviewed booking page", destination: url)
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingLink)
                Text(handoff.status == .confirmedByUser ? "Booking confirmed by you" : "Awaiting booking")
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingStatus)
                if handoff.status == .awaitingBooking {
                    Button("I confirmed this booking") { confirmBooking(handoff) }
                        .accessibilityIdentifier(AccessibilityID.trainingConfirmVenueBookingButton)
                }
                if handoff.calendarHoldID != nil {
                    Text(calendarHoldStatusText(handoff)).font(.footnote)
                } else {
                    Text("A calendar hold does not confirm a venue booking.")
                        .font(.footnote)
                }
            } else {
                Button("Offer booking link") { offerBooking(sourceURL: sourceURL(for: url), bookingURL: url) }
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingLink)
            }
        }
    }

    var currentHandoff: VenueBookingHandoff? {
        guard let identity = currentIdentity else { return nil }
        return venue.bookingHandoffs?.first { $0.identity == identity }
    }

    var currentIdentity: VenueBookingIdentity? {
        do {
            return try VenueBookingIdentity(
                venueID: venue.id,
                activityID: selectedActivityID,
                membershipID: membership.id
            )
        } catch {
            return nil
        }
    }

    var selectedActivityID: String {
        activityIDOverride
            ?? savedHandoffs.first?.identity.activityID
            ?? "new-gym-session"
    }

    var savedHandoffs: [VenueBookingHandoff] {
        venue.bookingHandoffs?.filter { $0.identity.membershipID == membership.id } ?? []
    }

    var activityOptions: [(id: String, title: String)] {
        newActivityOptions + savedHandoffs.map { handoff in
            (
                id: handoff.identity.activityID,
                title: "Saved booking \(handoff.identity.activityID.suffix(6))"
            )
        }
    }

    var activityID: Binding<String> {
        Binding(
            get: { selectedActivityID },
            set: { activityIDOverride = $0 }
        )
    }
}
