import BioCoachDomain
import SwiftUI

extension VenueMembershipEvidenceEditor {
    func saveEvidence() {
        do {
            let source = try requiredHTTPSURL(sourceURLText)
            let booking = try optionalHTTPSURL(bookingURLText)
            let evidence = try VenueMembershipEvidence(
                eligibility: selectedEligibility,
                sourceURL: source,
                excerpt: excerpt,
                bookingURL: booking
            )
            var records = venue.membershipEvidenceByMembershipID ?? [:]
            records[membership.id, default: []].append(evidence)
            venue.membershipEvidenceByMembershipID = records
            venue.eligibilityByMembershipID[membership.id] = venue.membershipEvidenceAssessment(
                for: membership.id
            ).eligibility
            onPersist()
            sourceURLText = ""
            excerpt = ""
            bookingURLText = ""
            selectedEligibility = .uncertain
            statusMessage = "Source saved. Conflicting or incomplete evidence remains uncertain."
        } catch {
            statusMessage = "Use an HTTPS source and excerpt. Booking links must use the same host."
        }
    }

    func calendarHoldStatusText(_ handoff: VenueBookingHandoff) -> String {
        handoff.status == .confirmedByUser
            ? "Calendar hold saved; booking confirmed by you."
            : "Calendar hold saved; venue booking is still awaiting."
    }

    func offerBooking(sourceURL: URL, bookingURL: URL) {
        do {
            let activityID: String
            if selectedActivityID.hasPrefix("new-") {
                activityID = "\(selectedActivityID)-\(UUID().uuidString)"
                activityIDOverride = activityID
            } else {
                activityID = selectedActivityID
            }
            let identity = try VenueBookingIdentity(
                venueID: venue.id,
                activityID: activityID,
                membershipID: membership.id
            )
            let handoff = try VenueBookingHandoff(
                identity: identity,
                sourceURL: sourceURL,
                bookingURL: bookingURL
            )
            .offering()
            try venue.saveBookingHandoff(handoff)
            onPersist()
        } catch {
            statusMessage = "The booking link needs a matching HTTPS source."
        }
    }

    func confirmBooking(_ handoff: VenueBookingHandoff) {
        do {
            try venue.saveBookingHandoff(handoff.confirmingByUser())
            onPersist()
        } catch {
            statusMessage = "Could not update the booking status."
        }
    }

    func sourceURL(for bookingURL: URL) -> URL {
        savedEvidence.first(where: { $0.bookingURL == bookingURL })?.sourceURL ?? bookingURL
    }

    func eligibilityLabel(_ value: VenueMembershipEligibility) -> String {
        switch value {
        case .eligible: "User-verified eligible"
        case .ineligible: "User-verified not eligible"
        case .uncertain: "Uncertain"
        }
    }

    func requiredHTTPSURL(_ value: String) throws -> URL {
        guard let url = URL(string: value), url.scheme?.lowercased() == "https", url.host != nil else {
            throw DomainValidationError.invalidMembershipEvidence
        }
        return url
    }

    func optionalHTTPSURL(_ value: String) throws -> URL? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return try requiredHTTPSURL(cleaned)
    }
}
