import Foundation
import SpindleCoach
import SpindleDomain
import Testing

@Suite("Public directory reader")
struct PublicDirectoryReaderTests {
    @Test("AC-1: two configured memberships are assessed from the same public directory")
    func verifiesTwoConfiguredMembershipsIndependently() async throws {
        let url = try testURL("https://club.example/memberships")
        let page = [
            "<h1>North Gym</h1>",
            "<p>Active Pass is accepted at North Gym.</p>",
            "<p>CityFit is valid at North Gym.</p>",
        ].joined()
        let reader = makeReader(page)

        let activePass = try await reader.read(
            directoryURL: url,
            venueName: "North Gym",
            membershipName: "Active Pass"
        )
        let cityFit = try await reader.read(
            directoryURL: url,
            venueName: "North Gym",
            membershipName: "CityFit"
        )

        #expect(activePass.eligibility == .eligible)
        #expect(cityFit.eligibility == .eligible)
        #expect(activePass.excerpt.localizedCaseInsensitiveContains("Active Pass"))
        #expect(cityFit.excerpt.localizedCaseInsensitiveContains("CityFit"))
    }

    @Test("AC-1: direct directory text verifies an explicit venue and membership claim")
    func verifiesExplicitPublicClaim() async throws {
        let url = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym locations.</p>"
        ))
        let reader = PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["93.184.216.34"]),
            transport: transport
        )

        let evidence = try await reader.read(
            directoryURL: url,
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .eligible)
        #expect(evidence.sourceURL == url)
        #expect(evidence.excerpt.localizedCaseInsensitiveContains("Active Pass"))
        #expect(!evidence.excerpt.contains("<p>"))
        #expect(await transport.lastRequestedURL() == url)
    }

    @Test("Lookup names may be 120 characters long and no longer")
    func lookupNameLength() async throws {
        let url = try testURL("https://club.example/memberships")
        let reader = makeReader("<p>Nothing here</p>")
        let longest = String(repeating: "a", count: 120)
        let evidence = try await reader.read(directoryURL: url, venueName: longest, membershipName: longest)
        #expect(evidence.sourceURL == url)
        await #expect(throws: PublicDirectoryReadError.unsafeURL) {
            try await reader.read(directoryURL: url, venueName: longest + "a", membershipName: longest)
        }
    }

    @Test("AC-1: a response exactly at the configured byte limit remains readable")
    func acceptsResponseAtByteLimit() async throws {
        let url = try testURL("https://club.example/memberships")
        let body = String(repeating: "x", count: 20)
        let reader = PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["93.184.216.34"]),
            transport: FixtureDirectoryTransport(.html(body), maximumBytes: 20),
            maximumBytes: 20
        )

        let evidence = try await reader.read(
            directoryURL: url,
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .uncertain)
    }

    @Test("AC-1: a missing membership fact remains uncertain")
    func missingMembershipIsUncertain() async throws {
        let reader = makeReader("<h1>North Gym</h1><p>Open daily.</p>")
        let evidence = try await reader.read(
            directoryURL: testURL("https://club.example/memberships"),
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .uncertain)
    }

    @Test("AC-1: conflicting source language stays uncertain")
    func conflictingMembershipLanguageIsUncertain() async throws {
        let reader = makeReader(
            "<h1>North Gym</h1><p>Active Pass is accepted. Active Pass is not accepted at this branch.</p>"
        )
        let evidence = try await reader.read(
            directoryURL: testURL("https://club.example/memberships"),
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .uncertain)
    }

    @Test("AC-1: unrelated access language does not establish membership support")
    func unrelatedTermsRemainUncertain() async throws {
        let reader = makeReader(
            "<h1>North Gym</h1><p>Active Pass renewals are available in March.</p>"
        )
        let evidence = try await reader.read(
            directoryURL: testURL("https://club.example/memberships"),
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .uncertain)
    }

    @Test("AC-1: a page without the configured venue identity stays uncertain")
    func wrongVenueIdentityIsUncertain() async throws {
        let reader = makeReader("<h1>South Gym</h1><p>Active Pass is accepted.</p>")
        let evidence = try await reader.read(
            directoryURL: testURL("https://club.example/memberships"),
            venueName: "North Gym",
            membershipName: "Active Pass"
        )

        #expect(evidence.eligibility == .uncertain)
    }

    @Test("AC-1: private DNS results, redirects, and oversized content are rejected")
    func rejectsUnsafeDestinationsAndResponses() async throws {
        let url = try testURL("https://club.example/memberships")
        let privateTransport = FixtureDirectoryTransport(.html("<h1>North Gym</h1>"))
        let privateReader = PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["10.0.0.7"]),
            transport: privateTransport
        )
        await #expect(throws: PublicDirectoryReadError.privateDestination) {
            try await privateReader.read(directoryURL: url, venueName: "North Gym", membershipName: "Pass")
        }
        #expect(await privateTransport.lastRequestedURL() == nil)

        let redirectReader = try makeReader(
            "<h1>North Gym</h1>",
            finalURL: testURL("https://elsewhere.example/moved")
        )
        await #expect(throws: PublicDirectoryReadError.redirectRejected) {
            try await redirectReader.read(directoryURL: url, venueName: "North Gym", membershipName: "Pass")
        }

        let oversizedReader = PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["93.184.216.34"]),
            transport: FixtureDirectoryTransport(.html(String(repeating: "x", count: 20)), maximumBytes: 8)
        )
        await #expect(throws: PublicDirectoryReadError.responseTooLarge) {
            try await oversizedReader.read(directoryURL: url, venueName: "North Gym", membershipName: "Pass")
        }

        let queriedURL = try testURL("https://club.example/memberships?token=private")
        await #expect(throws: PublicDirectoryReadError.unsafeURL) {
            try await makeReader("<p>North Gym</p>").read(
                directoryURL: queriedURL,
                venueName: "North Gym",
                membershipName: "Pass"
            )
        }

        let credentialedURL = try testURL("https://member:secret@club.example/memberships")
        #expect(throws: PublicDirectoryReadError.unsafeURL) {
            try PublicMembershipDirectoryReader.validateDirectoryURL(credentialedURL)
        }
        let localURL = try testURL("https://printer.local/memberships")
        #expect(throws: PublicDirectoryReadError.unsafeURL) {
            try PublicMembershipDirectoryReader.validateDirectoryURL(localURL)
        }
    }

    @Test("AC-1: private, link-local, loopback, and special addresses never reach HTTP")
    func rejectsAddressClassesBeforeRequestingContent() async throws {
        let url = try testURL("https://club.example/memberships")
        let blockedAddresses = [
            "127.0.0.1",
            "169.254.1.2",
            "172.16.0.1",
            "172.31.255.254",
            "192.0.0.8",
            "192.168.1.4",
            "198.18.0.1",
            "198.51.100.7",
            "203.0.113.10",
            "224.0.0.1",
            "::1",
            "fd00::1",
            "fe80::1",
            "::ffff:127.0.0.1",
            "2001:db8::1",
        ]

        for address in blockedAddresses {
            let transport = FixtureDirectoryTransport(.html("<p>North Gym</p>"))
            let reader = PublicMembershipDirectoryReader(
                resolver: FixturePublicHostResolver(addresses: [address]),
                transport: transport
            )
            await #expect(throws: PublicDirectoryReadError.privateDestination) {
                try await reader.read(directoryURL: url, venueName: "North Gym", membershipName: "Pass")
            }
            #expect(await transport.lastRequestedURL() == nil)
        }

        let public203Reader = PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["203.1.2.3"]),
            transport: FixtureDirectoryTransport(.html(
                "<h1>North Gym</h1><p>Pass is accepted at North Gym locations.</p>"
            ))
        )
        let allowed = try await public203Reader.read(
            directoryURL: url,
            venueName: "North Gym",
            membershipName: "Pass"
        )
        #expect(allowed.eligibility == .eligible)
    }

    private func makeReader(_ html: String, finalURL: URL? = nil) -> PublicMembershipDirectoryReader {
        PublicMembershipDirectoryReader(
            resolver: FixturePublicHostResolver(addresses: ["93.184.216.34"]),
            transport: FixtureDirectoryTransport(.html(html, finalURL: finalURL))
        )
    }
}

private struct FixturePublicHostResolver: PublicHostResolving {
    let addresses: [String]

    func addresses(for hostname: String) throws -> [String] {
        addresses
    }
}

private actor FixtureDirectoryTransport: PublicDirectoryHTTPTransport {
    private let response: PublicDirectoryHTTPResponse
    private let maximumBytes: Int
    private var requestedURL: URL?

    init(_ response: PublicDirectoryHTTPResponse, maximumBytes: Int = 128_000) {
        self.response = response
        self.maximumBytes = maximumBytes
    }

    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse {
        requestedURL = url
        guard self.maximumBytes <= maximumBytes, response.body.count <= self.maximumBytes else {
            throw PublicDirectoryReadError.responseTooLarge
        }
        return PublicDirectoryHTTPResponse(
            statusCode: response.statusCode,
            contentType: response.contentType,
            finalURL: response.finalURL ?? url,
            body: response.body
        )
    }

    func lastRequestedURL() -> URL? {
        requestedURL
    }
}

private extension PublicDirectoryHTTPResponse {
    static func html(_ value: String, finalURL: URL? = nil) -> Self {
        Self(
            statusCode: 200,
            contentType: "text/html; charset=utf-8",
            finalURL: finalURL,
            body: Data(value.utf8)
        )
    }
}

private func testURL(_ value: String) throws -> URL {
    try #require(URL(string: value))
}
