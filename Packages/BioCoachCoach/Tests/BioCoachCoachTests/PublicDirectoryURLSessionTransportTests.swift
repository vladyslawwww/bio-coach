import Foundation
import Testing

// WHITEBOX: Inject a URLProtocol fixture to exercise production delegate callbacks without a network.
@testable import BioCoachCoach
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

@Test("The public directory transport returns a successful HTTP response and its body")
func publicDirectoryTransportCompletesSuccessfulResponse() async throws {
    let url = try #require(URL(string: "https://club.example/memberships"))
    let transport = URLSessionPublicDirectoryTransport(protocolClasses: [DirectorySuccessProtocol.self])
    let response = try await transport.readPublicContent(from: url, maximumBytes: 1024)

    #expect(response.statusCode == 200)
    #expect(response.finalURL == url)
    #expect(response.body == Data("Gym directory".utf8))
}

@Test("The public directory transport accepts a body at its byte limit and rejects one byte more")
func publicDirectoryTransportEnforcesByteLimit() async throws {
    let url = try #require(URL(string: "https://club.example/memberships"))
    let transport = URLSessionPublicDirectoryTransport(protocolClasses: [DirectorySuccessProtocol.self])
    let length = Data("Gym directory".utf8).count
    let exact = try await transport.readPublicContent(from: url, maximumBytes: length)
    #expect(exact.body.count == length)
    await #expect(throws: (any Error).self) {
        try await transport.readPublicContent(from: url, maximumBytes: length - 1)
    }
}

private final class DirectorySuccessProtocol: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "club.example"
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard
            let url = request.url,
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/plain"]
            )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("Gym directory".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
