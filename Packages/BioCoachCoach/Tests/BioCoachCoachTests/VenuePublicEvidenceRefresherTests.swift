import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

@Suite("FAC-47 proactive public venue evidence")
struct VenuePublicEvidenceRefresherTests {
    // MARK: - Automatic, no per-call prompt; verified/uncertain citations preserved

    @Test("FAC-47: configured official directory is read proactively and verified citation is appended")
    func readsConfiguredDirectoryWithoutPrompt() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        let manual = try VenueMembershipEvidence(
            eligibility: .uncertain,
            sourceURL: testURL("https://club.example/terms"),
            excerpt: "Bring your membership card."
        )
        let preferences = makePreferences(
            directoryURL: directory.absoluteString,
            existingEvidence: [manual],
            existingEligibility: .uncertain
        )

        let result = await refresher.refresh(preferences: preferences)

        let venue = try #require(result.preferences.venues.first)
        let evidence = try #require(venue.membershipEvidenceByMembershipID?["pass-a"])
        // Manual citation is preserved; verified official citation is appended.
        #expect(evidence.contains(manual))
        let citation = try #require(evidence.first { $0.sourceURL == directory })
        #expect(citation.eligibility == .eligible)
        #expect(citation.excerpt.localizedCaseInsensitiveContains("Active Pass"))
        // Verified evidence plus a pre-existing uncertain manual note stays conservative.
        #expect(venue.eligibilityByMembershipID["pass-a"] == .uncertain)
        // Exactly one public request, to the configured directory only.
        #expect(await transport.requestedURLs() == [directory])
        let outcome = try #require(result.outcomes.first)
        guard case let .citation(outcomeEvidence) = outcome.result else {
            Issue.record("expected a citation outcome")
            return
        }
        #expect(outcomeEvidence == citation)
        #expect(outcome.venueID == venue.id)
        #expect(outcome.membershipID == "pass-a")
    }

    @Test("FAC-47: verified-only sources yield eligible eligibility")
    func verifiedOnlySourceYieldsEligible() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(directoryURL: directory.absoluteString)

        let result = await refresher.refresh(preferences: preferences)

        let venue = try #require(result.preferences.venues.first)
        #expect(venue.eligibilityByMembershipID["pass-a"] == .eligible)
        #expect(venue.membershipEvidenceAssessment(for: "pass-a").eligibility == .eligible)
    }

    @Test("FAC-47: missing membership fact stays an uncertain citation, not upgraded")
    func missingFactRemainsUncertain() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html("<h1>North Gym</h1><p>Open daily.</p>"))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(
            directoryURL: directory.absoluteString,
            existingEligibility: .eligible
        )

        let result = await refresher.refresh(preferences: preferences)

        let venue = try #require(result.preferences.venues.first)
        let evidence = try #require(venue.membershipEvidenceByMembershipID?["pass-a"]?.first)
        #expect(evidence.eligibility == .uncertain)
        // An existing uncertain official citation conflicts with nothing but stays uncertain.
        #expect(venue.eligibilityByMembershipID["pass-a"] == .uncertain)
    }

    @Test("FAC-47: explicit negative source stays ineligible citation")
    func negativeSourceStaysIneligible() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass has no access at this branch.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(directoryURL: directory.absoluteString)

        let result = await refresher.refresh(preferences: preferences)

        let venue = try #require(result.preferences.venues.first)
        #expect(venue.membershipEvidenceByMembershipID?["pass-a"]?.first?.eligibility == .ineligible)
        #expect(venue.eligibilityByMembershipID["pass-a"] == .ineligible)
    }

    @Test("FAC-47: changed directory terms replace the earlier automatic citation")
    func changedDirectoryTermsReplaceAutomaticCitation() async throws {
        let directory = try testURL("https://club.example/memberships")
        let manual = try VenueMembershipEvidence(
            eligibility: .eligible,
            sourceURL: directory,
            excerpt: "Staff confirmed Active Pass access."
        )
        let preferences = makePreferences(directoryURL: directory.absoluteString, existingEvidence: [manual])
        let earlier = await makeRefresher(transport: FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass has no access at this branch.</p>"
        ))).refresh(preferences: preferences)
        #expect(earlier.preferences.venues.first?.eligibilityByMembershipID["pass-a"] == .uncertain)

        let updated = await makeRefresher(transport: FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))).refresh(preferences: earlier.preferences)

        let venue = try #require(updated.preferences.venues.first)
        let evidence = try #require(venue.membershipEvidenceByMembershipID?["pass-a"])
        #expect(evidence.count == 2)
        #expect(evidence.contains(manual))
        #expect(venue.eligibilityByMembershipID["pass-a"] == .eligible)
    }

    // MARK: - Explicit labeled fallback

    @Test("FAC-47: no configured directory is an explicit non-blocking fallback, no request")
    func noConfiguredDirectoryFallback() async throws {
        let transport = FixtureDirectoryTransport(.html("<h1>North Gym</h1>"))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(directoryURL: nil, existingEligibility: .eligible)

        let result = await refresher.refresh(preferences: preferences)

        let outcome = try #require(result.outcomes.first)
        #expect(outcome.result == .fallback(.noConfiguredDirectory))
        #expect(outcome.result.fallbackLabel?.isEmpty == false)
        #expect(result.hasBlockingFallback == false)
        #expect(await transport.requestedURLs().isEmpty)
        // Unchanged local evidence and eligibility.
        #expect(result.preferences.venues.first?.eligibilityByMembershipID["pass-a"] == .eligible)
    }

    @Test("FAC-47: unsafe configured directory is labeled fallback and never read")
    func unsafeConfiguredDirectoryFallback() async throws {
        let unsafeValues = [
            "http://club.example/memberships",
            "https://localhost/memberships",
            "https://club.example/memberships?token=secret",
            "https://member:secret@club.example/memberships",
            "not a url",
        ]
        for value in unsafeValues {
            let transport = FixtureDirectoryTransport(.html("<h1>North Gym</h1>"))
            let refresher = makeRefresher(transport: transport)
            let preferences = makePreferences(directoryURL: value, existingEligibility: .eligible)

            let result = await refresher.refresh(preferences: preferences)

            let outcome = try #require(result.outcomes.first)
            #expect(outcome.result == .fallback(.unsafeConfiguredDirectory))
            #expect(outcome.result.fallbackLabel?.isEmpty == false)
            #expect(result.hasBlockingFallback)
            #expect(await transport.requestedURLs().isEmpty)
            #expect(result.preferences.venues.first?.eligibilityByMembershipID["pass-a"] == .eligible)
        }
    }

    @Test("FAC-47: source cannot be reached is labeled fallback; saved evidence unchanged, not upgraded")
    func sourceUnreachableFallback() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(failure: PublicDirectoryReadError.invalidResponse)
        let refresher = makeRefresher(transport: transport)
        let manual = try VenueMembershipEvidence(
            eligibility: .eligible,
            sourceURL: testURL("https://club.example/terms"),
            excerpt: "Active Pass members receive access."
        )
        let preferences = makePreferences(
            directoryURL: directory.absoluteString,
            existingEvidence: [manual],
            existingEligibility: .eligible
        )

        let result = await refresher.refresh(preferences: preferences)

        let outcome = try #require(result.outcomes.first)
        #expect(outcome.result == .fallback(.sourceUnreachable(.invalidResponse)))
        #expect(outcome.result.fallbackLabel?.isEmpty == false)
        #expect(result.hasBlockingFallback)
        let venue = try #require(result.preferences.venues.first)
        // Saved verified citation preserved; nothing added, nothing downgraded or upgraded.
        #expect(venue.membershipEvidenceByMembershipID?["pass-a"] == [manual])
        #expect(venue.eligibilityByMembershipID["pass-a"] == .eligible)
    }

    @Test("FAC-47: repeated refresh is idempotent; no duplicate citations")
    func repeatedRefreshIsIdempotent() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(directoryURL: directory.absoluteString)

        let once = await refresher.refresh(preferences: preferences)
        let twice = await refresher.refresh(preferences: once.preferences)

        let count = try #require(twice.preferences.venues.first?.membershipEvidenceByMembershipID?["pass-a"]?
            .count)
        #expect(count == 1)
        #expect(once.preferences == twice.preferences)
    }

    // MARK: - Privacy boundaries

    @Test("FAC-47: no health, calendar, photo, or private data in public requests; no query added")
    func privacyBoundary() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        // Private-looking local data that must never leave the device.
        var preferences = makePreferences(directoryURL: directory.absoluteString)
        preferences.venues[0].name = "North Gym"
        preferences.memberships[0].name = "Active Pass"

        _ = await refresher.refresh(preferences: preferences)

        let requested = await transport.requestedURLs()
        #expect(requested == [directory])
        let joined = requested.map(\.absoluteString).joined(separator: " ")
        #expect(joined == directory.absoluteString)
        // No query items appended; no health/calendar/photo/private keys.
        #expect(!joined.contains("?"))
        for marker in ["health", "sleep", "mood", "calendar", "photo", "private", "secret", "token", "hrv"] {
            #expect(!joined.localizedCaseInsensitiveContains(marker))
        }
    }

    // MARK: - Scoping

    @Test("FAC-47: venue and membership filters scope which configured lookups run")
    func scopingFilters() async throws {
        let directory = try testURL("https://club.example/memberships")
        let transport = FixtureDirectoryTransport(.html(
            "<h1>North Gym</h1><p>Active Pass is accepted at North Gym.</p>"
        ))
        let refresher = makeRefresher(transport: transport)
        let preferences = makePreferences(directoryURL: directory.absoluteString)

        let scoped = await refresher.refresh(
            preferences: preferences,
            venueIDs: ["other-venue"],
            membershipIDs: ["other-membership"]
        )

        #expect(scoped.outcomes.isEmpty)
        #expect(await transport.requestedURLs().isEmpty)
        #expect(scoped.preferences == preferences)
    }

    // MARK: - Helpers

    private func makeRefresher(transport: FixtureDirectoryTransport) -> VenuePublicEvidenceRefresher {
        VenuePublicEvidenceRefresher(
            reader: PublicMembershipDirectoryReader(
                resolver: FixturePublicHostResolver(addresses: ["93.184.216.34"]),
                transport: transport
            )
        )
    }

    private func makePreferences(
        directoryURL: String?,
        existingEvidence: [VenueMembershipEvidence] = [],
        existingEligibility: VenueMembershipEligibility = .uncertain
    ) -> TrainingVenuePreferences {
        let membership = GymMembershipProfile(
            id: "pass-a",
            name: "Active Pass",
            monthlyFee: 30,
            currencyCode: "USD"
        )
        var directoryMap: [String: String] = [:]
        if let directoryURL {
            directoryMap["pass-a"] = directoryURL
        }
        let venue = TrainingVenueProfile(
            id: "venue-1",
            name: "North Gym",
            eligibilityByMembershipID: ["pass-a": existingEligibility],
            membershipEvidenceByMembershipID: existingEvidence.isEmpty ? nil : ["pass-a": existingEvidence],
            membershipDirectoryURLByMembershipID: directoryMap.isEmpty ? nil : directoryMap
        )
        return TrainingVenuePreferences(
            memberships: [membership],
            venues: [venue],
            defaultMembershipID: "pass-a"
        )
    }

    private func testURL(_ value: String) throws -> URL {
        try #require(URL(string: value))
    }
}

private extension VenuePublicEvidenceLookupResult {
    var fallbackLabel: String? {
        guard case let .fallback(reason) = self else { return nil }
        return reason.label
    }
}

private struct FixturePublicHostResolver: PublicHostResolving {
    let addresses: [String]

    func addresses(for hostname: String) throws -> [String] {
        addresses
    }
}

private actor FixtureDirectoryTransport: PublicDirectoryHTTPTransport {
    private let response: PublicDirectoryHTTPResponse?
    private let failure: PublicDirectoryReadError?
    private var requested: [URL] = []

    init(_ response: PublicDirectoryHTTPResponse, maximumBytes _: Int = 128_000) {
        self.response = response
        failure = nil
    }

    init(failure: PublicDirectoryReadError) {
        response = nil
        self.failure = failure
    }

    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse {
        requested.append(url)
        if let failure {
            throw failure
        }
        guard let response else { throw PublicDirectoryReadError.invalidResponse }
        return PublicDirectoryHTTPResponse(
            statusCode: response.statusCode,
            contentType: response.contentType,
            finalURL: response.finalURL ?? url,
            body: response.body
        )
    }

    func requestedURLs() -> [URL] {
        requested
    }
}

private extension PublicDirectoryHTTPResponse {
    static func html(_ value: String) -> Self {
        Self(
            statusCode: 200,
            contentType: "text/html; charset=utf-8",
            finalURL: nil,
            body: Data(value.utf8)
        )
    }
}
