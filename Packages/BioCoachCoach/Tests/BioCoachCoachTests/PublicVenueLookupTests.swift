import BioCoachCoach
import Foundation
import Testing

@Suite("Public venue eligibility lookup")
struct PublicVenueLookupTests {
    @Test("AC-1: adapter sends only venue and membership facts and returns public evidence")
    func adapterRequestIsPrivacyBounded() async throws {
        let evidence = try [PublicMembershipEvidence(
            eligible: true,
            sourceURL: fixtureURL("https://gym.example/memberships"),
            excerpt: "Partner membership accepted",
            bookingURL: fixtureURL("https://gym.example/book")
        )]
        let transport = try FixtureVenueTransport(response: JSONEncoder().encode(evidence))
        let adapter = try JSONPublicMembershipEvidenceSource(
            endpoint: fixtureURL("https://provider.example/lookup"),
            transport: transport
        )
        let results = try await MembershipEligibilityVerifier(source: adapter)
            .verify(venueName: "North Gym", memberships: ["Active Pass", "City Pass"])

        #expect(results.count == 2)
        #expect(results.allSatisfy { $0.eligibility == .eligible })
        let expectedBookingURL = try fixtureURL("https://gym.example/book")
        #expect(results.first?.trustedBookingURL == expectedBookingURL)
        let sent = await transport.requestBodies()
        let objects = try sent
            .map { try #require(JSONSerialization.jsonObject(with: $0) as? [String: String]) }
        #expect(objects == [
            ["venueName": "North Gym", "membershipName": "Active Pass"],
            ["venueName": "North Gym", "membershipName": "City Pass"],
        ])
    }

    @Test("AC-1: missing or conflicting claims remain uncertain")
    func uncertainEvidence() throws {
        let source = try fixtureURL("https://gym.example/eligibility")
        let missing = MembershipEligibilityResult(
            request: .init(venueName: "Gym", membershipName: "Pass"),
            evidence: []
        )
        let conflict = MembershipEligibilityResult(
            request: .init(venueName: "Gym", membershipName: "Pass"),
            evidence: [
                .init(eligible: true, sourceURL: source, excerpt: "Accepted"),
                .init(eligible: false, sourceURL: source, excerpt: "Not accepted"),
            ]
        )
        #expect(missing.eligibility == .uncertain)
        #expect(conflict.eligibility == .uncertain)
    }

    @Test("AC-1: booking link must use HTTPS on the verified source host")
    func bookingLinkTrust() throws {
        let source = try fixtureURL("https://gym.example/eligibility")
        let request = PublicVenueLookupRequest(venueName: "Gym", membershipName: "Pass")
        let unsafe = try MembershipEligibilityResult(request: request, evidence: [
            .init(
                eligible: true,
                sourceURL: source,
                excerpt: "Accepted",
                bookingURL: fixtureURL("https://evil.example/book")
            ),
        ])
        let insecureSource = try MembershipEligibilityResult(request: request, evidence: [
            .init(
                eligible: true,
                sourceURL: fixtureURL("http://gym.example/eligibility"),
                excerpt: "Accepted",
                bookingURL: fixtureURL("http://gym.example/book")
            ),
        ])
        #expect(unsafe.trustedBookingURL == nil)
        #expect(insecureSource.eligibility == .uncertain)
        #expect(insecureSource.trustedBookingURL == nil)
    }

    @Test("AC-1: awaiting booking, user confirmation, and a calendar hold are distinct")
    func bookingStatesStayDistinct() throws {
        let link = try fixtureURL("https://gym.example/book")
        let offered = VenueBookingHandoff(bookingURL: link, hasLocalCalendarHold: true).offering()
        #expect(offered.status == .awaitingBooking)
        #expect(offered.hasLocalCalendarHold)
        #expect(offered.confirmingByUser().status == .confirmedByUser)
        #expect(VenueBookingHandoff(bookingURL: nil).offering().status == .notOffered)
    }
}

private actor FixtureVenueTransport: PublicVenueHTTPTransport {
    private let response: Data
    private var bodies: [Data] = []

    init(response: Data) {
        self.response = response
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        bodies.append(request.httpBody ?? Data())
        let response = try requireHTTPResponse(url: request.url)
        return (self.response, response)
    }

    func requestBodies() -> [Data] {
        bodies
    }
}

private func requireHTTPResponse(url: URL?) throws -> HTTPURLResponse {
    guard let url, let response = HTTPURLResponse(
        url: url,
        statusCode: 200,
        httpVersion: "HTTP/1.1",
        headerFields: ["Content-Type": "application/json"]
    ) else {
        throw PublicVenueLookupError.invalidResponse
    }
    return response
}

private func fixtureURL(_ value: String) throws -> URL {
    guard let url = URL(string: value) else { throw PublicVenueLookupError.invalidResponse }
    return url
}
