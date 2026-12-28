import BioCoachCoach
import Testing

@Suite("System public host resolver")
struct PublicHostResolverTests {
    @Test("Resolves loopback IP literal cleanly without external network")
    func resolvesLoopbackAddress() throws {
        let addresses = try SystemPublicHostResolver().addresses(for: "127.0.0.1")
        #expect(addresses == ["127.0.0.1"])
    }
}
