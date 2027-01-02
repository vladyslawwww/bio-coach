import Foundation
import SpindleClew
import Testing

struct ClewResearchTests {
    @Test("AC-1 calculations reject undefined and overflowing results")
    func arithmetic() {
        #expect(ClewCalculation.evaluate("add", 60, 2.5) == 62.5)
        #expect(ClewCalculation.evaluate("subtract", 60, 2.5) == 57.5)
        #expect(ClewCalculation.evaluate("multiply", 60, 8) == 480)
        #expect(ClewCalculation.evaluate("divide", 480, 8) == 60)
        #expect(ClewCalculation.evaluate("percent_change", 80, 90) == 12.5)
        #expect(ClewCalculation.evaluate("percent_change", 0, 90) == nil)
        #expect(ClewCalculation.evaluate("divide", 10, 0) == nil)
        #expect(ClewCalculation.evaluate("multiply", .greatestFiniteMagnitude, 2) == nil)
        #expect(ClewCalculation.evaluate("add", .nan, 2) == nil)
    }

    @Test("AC-3 study citations exclude missing and malformed PubMed identifiers")
    func literature() async throws {
        let studies = try await ClewResearch.studies("strength", transport: StudyFixture())
        #expect(studies.map(\.source) == ["https://pubmed.ncbi.nlm.nih.gov/123/"])
        #expect(studies.first?.abstractText == "Example abstract")
        let other = try await ClewResearch.studies("strength", transport: StudyFixture(firstID: "../"))
        #expect(other.isEmpty)
    }

    @Test("A study question of up to 120 characters is sent, a longer one is not") func questionLength()
        async throws
    {
        let longest = String(repeating: "a", count: 120)
        #expect(try await !ClewResearch.studies(longest, transport: StudyFixture()).isEmpty)
        await #expect(throws: PublicWebError.unsafeURL) {
            try await ClewResearch.studies(longest + "a", transport: StudyFixture())
        }
    }

    @Test("A search of up to 120 characters is sent, a longer one is not") func searchLength() async throws {
        let longest = String(repeating: "a", count: 120)
        #expect(try await !ClewResearch.search(longest, transport: WikiFixture(query: longest)).isEmpty)
        await #expect(throws: PublicWebError.unsafeURL) {
            try await ClewResearch.search(longest + "a", transport: WikiFixture(query: longest + "a"))
        }
    }

    @Test("An answer of up to 64,000 bytes is read, a longer one is not") func answerSize() async throws {
        #expect(try await !ClewResearch.search("row", transport: WikiFixture(query: "row", size: 64000))
            .isEmpty)
        await #expect(throws: PublicWebError.invalidResponse) {
            try await ClewResearch.search("row", transport: WikiFixture(query: "row", size: 64001))
        }
    }

    @Test("AC-2 sources use the article ID and omit unrelated image hosts")
    func research() async throws {
        let pages = try await ClewResearch.search("row & limit=500", transport: WikiFixture())
        #expect(pages.first?.source == "https://en.wikipedia.org/?curid=12")
        #expect(pages.first?.image == nil)
        #expect(pages.last?.image == "https://upload.wikimedia.org/wikipedia/commons/a.jpg")
    }
}

private struct WikiFixture: PublicWebTransport {
    var query = "row & limit=500"
    /// Padded with spaces to this many bytes.
    var size = 0

    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicWebResponse {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items?.first { $0.name == "gsrsearch" }?.value == query)
        #expect(url.host == "en.wikipedia.org")
        let data = """
        {"query":{"pages":[
          {"pageid":12,"title":"Row","extract":"A row","thumbnail":{"source":"https://example.org/a.jpg"}},
          {"pageid":14,"title":"Lift","extract":"A lift",
           "thumbnail":{"source":"https://upload.wikimedia.org/wikipedia/commons/a.jpg"}}]}}
        """
        let padding = String(repeating: " ", count: max(0, size - data.utf8.count))
        return PublicWebResponse(
            statusCode: 200,
            contentType: "application/json",
            finalURL: url,
            body: Data((data + padding).utf8)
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
