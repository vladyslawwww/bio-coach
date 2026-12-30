import BioCoachCoach
import Foundation
import Testing

@Suite("Exercise demo metadata verification")
struct ExerciseDemoVerifierTests {
    @Test("AC-1: verifies candidates from public metadata and ranks preferred channels")
    func verifiesAndRanksPreferredSources() async throws {
        let first = try #require(URL(string: "https://www.youtube.com/watch?v=abcdefghijk"))
        let second = try #require(URL(string: "https://www.youtube.com/watch?v=lmnopqrstuv"))
        let transport = DemoMetadataFixtureTransport(responses: [
            "abcdefghijk": #"{"title":"Single-arm band row tutorial","author_name":"Coach A"}"#,
            "lmnopqrstuv": #"{"title":"How to do Single-arm band row","author_name":"Coach B"}"#,
        ])
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let candidates = [
            ExerciseDemoCandidate(
                exerciseName: "Single-arm band row",
                youtubeURL: first.absoluteString,
                source: "Coach A"
            ),
            ExerciseDemoCandidate(
                exerciseName: "Single-arm band row",
                youtubeURL: second.absoluteString,
                source: "Coach B"
            ),
        ]

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: candidates,
            preferredSources: ["Coach B"]
        )

        #expect(result == second.absoluteString)
        #expect(await transport.requestedURLs().count == 2)
        #expect(await transport.requestedURLs()
            .allSatisfy { $0.host == "www.youtube.com" && $0.path == "/oembed" })
    }

    @Test("AC-2: outbound requests contain only validated video IDs, never model supplied URLs")
    func keepsCandidateURLsOutOfMetadataLookup() async {
        let transport = DemoMetadataFixtureTransport(responses: [
            "abcdefghijk": #"{"title":"Single-arm band row","author_name":"Coach A"}"#,
        ])
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let unsafe = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtube.com.evil.example/watch?v=abcdefghijk&private=secret",
            source: "Coach A"
        )
        let candidate = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtu.be/abcdefghijk?feature=shared",
            source: "Coach A"
        )

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: [unsafe, candidate],
            preferredSources: []
        )
        let urls = await transport.requestedURLs()

        #expect(result == "https://www.youtube.com/watch?v=abcdefghijk")
        #expect(urls.count == 1)
        #expect(urls.first?.host == "www.youtube.com")
        let endpoint = urls.first.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        #expect(endpoint?.queryItems?.contains(where: { $0.name == "private" }) == false)
    }

    @Test("AC-3: rejects metadata that does not match the proposed exercise and source")
    func rejectsMetadataMismatchAndMalformedIDs() async {
        let transport = DemoMetadataFixtureTransport(responses: [
            "abcdefghijk": #"{"title":"Bench press tutorial","author_name":"Coach A"}"#,
            "lmnopqrstuv": #"{"title":"Single-arm band row","author_name":"Different Coach"}"#,
        ])
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let candidates = [
            ExerciseDemoCandidate(
                exerciseName: "Single-arm band row",
                youtubeURL: "https://youtu.be/abcdefghijk",
                source: "Coach A"
            ),
            ExerciseDemoCandidate(
                exerciseName: "Single-arm band row",
                youtubeURL: "https://youtu.be/lmnopqrstuv",
                source: "Coach B"
            ),
            ExerciseDemoCandidate(
                exerciseName: "Single-arm band row",
                youtubeURL: "https://youtu.be/not-an-id",
                source: "Coach C"
            ),
        ]

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: candidates,
            preferredSources: ["Coach A", "Coach B", "Coach C"]
        )

        #expect(result == nil)
        #expect(await transport.requestedURLs().count == 2)
    }

    @Test("AC-4: metadata lookup faults produce no unverified link")
    func lookupFaultReturnsNoLink() async {
        let transport = DemoMetadataFixtureTransport(responses: [:], fails: true)
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let candidate = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtu.be/abcdefghijk",
            source: "Coach A"
        )

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: [candidate],
            preferredSources: []
        )

        #expect(result == nil)
    }

    @Test("AC-4: accepts an exact 120-character verified source name")
    func acceptsSourceNameAtExactMaxLength() async {
        let maxLengthSource = String(repeating: "A", count: 120)
        let transport = DemoMetadataFixtureTransport(responses: [
            "abcdefghijk": #"{"title":"Single-arm band row","author_name":"\#(maxLengthSource)"}"#,
        ])
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let candidate = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtu.be/abcdefghijk",
            source: maxLengthSource
        )

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: [candidate],
            preferredSources: [maxLengthSource]
        )

        #expect(result == "https://www.youtube.com/watch?v=abcdefghijk")
    }

    @Test("AC-5: accepts metadata payload at exact maximum byte limit")
    func acceptsMetadataAtExactByteCap() async {
        let base = #"{"title":"Single-arm band row","author_name":"Jeff Nippard"}"#
        let padding = max(0, YouTubeExerciseDemoVerifier.maximumMetadataBytes - base.utf8.count)
        let exactPayload = base + String(repeating: " ", count: padding)
        let transport = DemoMetadataFixtureTransport(responses: ["abcdefghijk": exactPayload])
        let verifier = YouTubeExerciseDemoVerifier(transport: transport)
        let candidate = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtu.be/abcdefghijk",
            source: "Jeff Nippard"
        )

        let result = await verifier.verifiedDemoURL(
            for: "single-arm-band-row",
            candidates: [candidate],
            preferredSources: ["Jeff Nippard"]
        )

        #expect(result == "https://www.youtube.com/watch?v=abcdefghijk")
    }
}

private actor DemoMetadataFixtureTransport: YouTubeMetadataHTTPTransport {
    private let responses: [String: String]
    private let fails: Bool
    private var requests: [URL] = []

    init(responses: [String: String], fails: Bool = false) {
        self.responses = responses
        self.fails = fails
    }

    func fetchMetadata(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse {
        requests.append(url)
        if fails {
            throw PublicDirectoryReadError.invalidResponse
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let videoURL = components?.queryItems?.first(where: { $0.name == "url" })?.value
        let videoComponents = videoURL.flatMap(URLComponents.init(string:))
        let identifier = videoComponents?.queryItems?.first(where: { $0.name == "v" })?.value ?? ""
        let body = Data((responses[identifier] ?? "{}").utf8)
        return PublicDirectoryHTTPResponse(
            statusCode: 200,
            contentType: "application/json",
            finalURL: url,
            body: body
        )
    }

    func requestedURLs() -> [URL] {
        requests
    }
}
