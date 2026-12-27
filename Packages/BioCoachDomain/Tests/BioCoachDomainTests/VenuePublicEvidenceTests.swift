import BioCoachDomain
import Foundation
import Testing

@Suite("Venue membership evidence")
struct VenuePublicEvidenceTests {
    @Test("AC-1: missing or conflicting public evidence remains uncertain")
    func missingAndConflictingSourcesRemainUncertain() throws {
        let officialSource = try testURL("https://gym.example/membership")
        let missing = VenueMembershipEvidenceAssessment(evidence: [])
        let conflict = try VenueMembershipEvidenceAssessment(evidence: [
            VenueMembershipEvidence(
                eligibility: .eligible,
                sourceURL: officialSource,
                excerpt: "Partner card accepted"
            ),
            VenueMembershipEvidence(
                eligibility: .ineligible,
                sourceURL: officialSource,
                excerpt: "Not valid at this location"
            ),
        ])

        #expect(missing.eligibility == .uncertain)
        #expect(conflict.eligibility == .uncertain)
        #expect(conflict.trustedBookingURL == nil)
    }

    @Test("AC-1: only a direct HTTPS same-source booking link is offerable")
    func bookingLinkRequiresSamePublicSource() throws {
        let source = try testURL("https://gym.example/access")
        let booking = try testURL("https://gym.example/book")
        let assessment = try VenueMembershipEvidenceAssessment(evidence: [
            VenueMembershipEvidence(
                eligibility: .eligible,
                sourceURL: source,
                excerpt: "Active Pass is accepted at the Downtown Club.",
                bookingURL: booking
            ),
        ])

        #expect(assessment.eligibility == .eligible)
        #expect(assessment.trustedBookingURL == booking)
    }

    @Test("AC-1: non-HTTPS evidence and cross-site booking links are rejected")
    func unsafeEvidenceURLsAreRejected() throws {
        let insecure = try testURL("http://gym.example/access")
        let source = try testURL("https://gym.example/access")
        let otherSite = try testURL("https://booking-vendor.example/book")

        #expect(throws: DomainValidationError.invalidMembershipEvidence) {
            try VenueMembershipEvidence(eligibility: .eligible, sourceURL: insecure, excerpt: "Accepted")
        }
        #expect(throws: DomainValidationError.invalidMembershipEvidence) {
            try VenueMembershipEvidence(
                eligibility: .eligible,
                sourceURL: source,
                excerpt: "Accepted",
                bookingURL: otherSite
            )
        }
    }

    @Test("AC-1: removing a reviewed source returns membership eligibility to uncertain")
    func removingEvidenceRestoresUncertainEligibility() throws {
        let evidence = try VenueMembershipEvidence(
            eligibility: .eligible,
            sourceURL: testURL("https://gym.example/access"),
            excerpt: "Active Pass accepted"
        )
        var venue = TrainingVenueProfile(
            id: "venue-a",
            name: "Gym",
            eligibilityByMembershipID: ["pass-a": .eligible],
            membershipEvidenceByMembershipID: ["pass-a": [evidence]]
        )

        venue.removeMembershipEvidence(membershipID: "pass-a", at: 0)

        #expect(venue.eligibilityByMembershipID["pass-a"] == .uncertain)
        #expect(venue.membershipEvidenceByMembershipID?["pass-a"]?.isEmpty == true)
    }

    @Test("AC-1: booking handoff identity is stable per venue, activity, and membership")
    func bookingIdentitySeparatesVenueActivityAndMembership() throws {
        let activityID = "planned-gym-uuid-55"
        let first = try VenueBookingIdentity(
            venueID: "venue-a",
            activityID: activityID,
            membershipID: "pass-a"
        )
        let same = try VenueBookingIdentity(
            venueID: "venue-a",
            activityID: activityID,
            membershipID: "pass-a"
        )
        let otherActivity = try VenueBookingIdentity(
            venueID: "venue-a",
            activityID: "planned-gym-uuid-56",
            membershipID: "pass-a"
        )
        let link = try testURL("https://gym.example/book")
        let source = try testURL("https://gym.example/access")
        let awaiting = try VenueBookingHandoff(identity: first, sourceURL: source, bookingURL: link)
            .offering()

        #expect(first.id == same.id)
        #expect(first.id != otherActivity.id)
        #expect(awaiting.status == .awaitingBooking)
        let confirmed = awaiting.confirmingByUser()
        #expect(confirmed.status == .confirmedByUser)

        var venue = TrainingVenueProfile(id: "venue-a", name: "Gym")
        try venue.saveBookingHandoff(awaiting)
        try venue.saveBookingHandoff(confirmed)
        #expect(venue.bookingHandoffs?.count == 1)
        #expect(venue.bookingHandoffs?.first?.status == .confirmedByUser)
        venue.removeBookingHandoff(identity: first)
        #expect(venue.bookingHandoffs?.isEmpty == true)
    }
}

private func testURL(_ value: String) throws -> URL {
    try #require(URL(string: value))
}
