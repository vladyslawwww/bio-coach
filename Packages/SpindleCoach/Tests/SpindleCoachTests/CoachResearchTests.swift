import Foundation
import SpindleCoach
import Testing

struct CoachResearchTests {
    @Test("AC-1 calculations reject undefined and overflowing results")
    func arithmetic() {
        #expect(CoachCalculation.evaluate("add", 60, 2.5) == 62.5)
        #expect(CoachCalculation.evaluate("subtract", 60, 2.5) == 57.5)
        #expect(CoachCalculation.evaluate("multiply", 60, 8) == 480)
        #expect(CoachCalculation.evaluate("divide", 480, 8) == 60)
        #expect(CoachCalculation.evaluate("percent_change", 80, 90) == 12.5)
        #expect(CoachCalculation.evaluate("divide", 10, 0) == nil)
        #expect(CoachCalculation.evaluate("multiply", .greatestFiniteMagnitude, 2) == nil)
        #expect(CoachCalculation.evaluate("add", .nan, 2) == nil)
    }

    @Test("AC-3 study citations exclude missing and malformed PubMed identifiers")
    func literature() async throws {
        let studies = try await CoachResearch.studies("strength", transport: StudyFixture())
        #expect(studies.map(\.source) == ["https://pubmed.ncbi.nlm.nih.gov/123/"])
        #expect(studies.first?.abstractText == "Example abstract")
        let other = try await CoachResearch.studies("strength", transport: StudyFixture(firstID: "../"))
        #expect(other.isEmpty)
    }

    @Test("AC-2 sources use the article ID and omit unrelated image hosts")
    func research() async throws {
        let pages = try await CoachResearch.search("row & limit=500", transport: WikiFixture())
        #expect(pages.first?.source == "https://en.wikipedia.org/?curid=12")
        #expect(pages.first?.image == nil)
        #expect(pages.last?.image == "https://upload.wikimedia.org/wikipedia/commons/a.jpg")
    }
}

private struct WikiFixture: PublicWebTransport {
    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicWebResponse {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items?.first { $0.name == "gsrsearch" }?.value == "row & limit=500")
        #expect(url.host == "en.wikipedia.org")
        let data = """
        {"query":{"pages":[
          {"pageid":12,"title":"Row","extract":"A row","thumbnail":{"source":"https://example.org/a.jpg"}},
          {"pageid":14,"title":"Lift","extract":"A lift",
           "thumbnail":{"source":"https://upload.wikimedia.org/wikipedia/commons/a.jpg"}}]}}
        """
        return PublicWebResponse(
            statusCode: 200,
            contentType: "application/json",
            finalURL: url,
            body: Data(data.utf8)
        )
    }
}

/// Four records, although only three are asked for and used.
private struct StudyFixture: PublicWebTransport {
    var firstID = "123"

    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicWebResponse {
        #expect(url.host == "www.ebi.ac.uk")
        let data = """
        {"resultList":{"result":[
        {"pmid":"\(firstID)","title":"Exercise","abstractText":"Example abstract"},
        {"pmid":"0","title":"Zero ID"},{"title":"No ID"},{"pmid":"12","title":"Fourth"}]}}
        """
        return PublicWebResponse(
            statusCode: 200,
            contentType: "application/json",
            finalURL: url,
            body: Data(data.utf8)
        )
    }
}
