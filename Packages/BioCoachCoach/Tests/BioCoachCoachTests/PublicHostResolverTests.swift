import BioCoachCoach
import Foundation
import Testing

@Suite("System public host resolver")
struct PublicHostResolverTests {
    @Test("Resolves loopback IP literal cleanly without external network")
    func resolvesLoopbackAddress() throws {
        let addresses = try SystemPublicHostResolver().addresses(for: "127.0.0.1")
        #expect(addresses == ["127.0.0.1"])
    }

    @Test("Rejects 6to4 reserved IPv6 addresses while accepting global unicast IPv6")
    func rejects6to4AndAcceptsGlobalIPv6() async throws {
        let url = try #require(URL(string: "https://clubs.example.com/directory"))
        let body = Data("<html><body>Gym Alpha accepts Membership One</body></html>".utf8)
        let sixToFourReader = PublicMembershipDirectoryReader(
            resolver: FixedHostResolver(addresses: ["2002:0101::1"]),
            transport: FixedDirectoryTransport(url: url, body: body)
        )
        await #expect(throws: PublicDirectoryReadError.privateDestination) {
            _ = try await sixToFourReader.read(
                directoryURL: url,
                venueName: "Gym Alpha",
                membershipName: "Membership One"
            )
        }

        let publicReader = PublicMembershipDirectoryReader(
            resolver: FixedHostResolver(addresses: ["2606:4700:4700::1111"]),
            transport: FixedDirectoryTransport(url: url, body: body)
        )
        let evidence = try await publicReader.read(
            directoryURL: url,
            venueName: "Gym Alpha",
            membershipName: "Membership One"
        )
        #expect(evidence.sourceURL == url)

        let publicIPv4Reader = PublicMembershipDirectoryReader(
            resolver: FixedHostResolver(addresses: ["8.64.1.1"]),
            transport: FixedDirectoryTransport(url: url, body: body)
        )
        let ipv4Evidence = try await publicIPv4Reader.read(
            directoryURL: url,
            venueName: "Gym Alpha",
            membershipName: "Membership One"
        )
        #expect(ipv4Evidence.sourceURL == url)
    }
}

private struct FixedHostResolver: PublicHostResolving {
    let addresses: [String]
    func addresses(for _: String) throws -> [String] {
        addresses
    }
}

private struct FixedDirectoryTransport: PublicDirectoryHTTPTransport {
    let url: URL
    let body: Data
    func readPublicContent(from _: URL, maximumBytes _: Int) async throws -> PublicDirectoryHTTPResponse {
        PublicDirectoryHTTPResponse(
            statusCode: 200,
            contentType: "text/html; charset=utf-8",
            finalURL: url,
            body: body
        )
    }
}
