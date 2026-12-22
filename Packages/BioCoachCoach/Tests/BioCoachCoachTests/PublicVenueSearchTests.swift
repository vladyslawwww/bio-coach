import BioCoachCoach
import Foundation
import Testing

@Suite("Public venue search route")
struct PublicVenueSearchTests {
    @Test("AC-1: in-app search URL sends only venue and membership names")
    func queryContainsOnlyTypedPublicFacts() throws {
        let venueName = "North Gym"
        let membershipName = "Active Pass"
        let url = try PublicVenueSearchURLBuilder.searchURL(
            venueName: venueName,
            membershipName: membershipName
        )
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = try #require(components.queryItems?.first(where: { $0.name == "q" })?.value)

        #expect(components.host == "www.google.com")
        #expect(components.path == "/search")
        #expect(query == "North Gym Active Pass")
        #expect(components.queryItems?.count == 1)
    }

    @Test("AC-1: blank public facts do not create a search route")
    func blankFactsAreRejected() {
        do {
            _ = try PublicVenueSearchURLBuilder.searchURL(venueName: "Gym", membershipName: " ")
            Issue.record("Blank membership facts should not create a public query")
        } catch PublicVenueSearchError.invalidQuery {
            #expect(Bool(true))
        } catch {
            Issue.record("Unexpected public search error: \(error)")
        }
    }
}
