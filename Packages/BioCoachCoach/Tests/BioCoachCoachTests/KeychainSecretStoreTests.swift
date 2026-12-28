import Foundation
import Testing

// WHITEBOX: Inject the Security lookup so tests never open the system Keychain.
@testable import BioCoachCoach

#if canImport(Security)
    import Security

    struct KeychainSecretStoreTests {
        @Test("AC-1 reads a successful Keychain item and treats a missing item as unpaired")
        func pairingLookup() async throws {
            let stored = KeychainSecretStore { _ in (errSecSuccess, Data("fixture-token".utf8)) }
            let empty = KeychainSecretStore { _ in (errSecItemNotFound, nil) }
            #expect(try await stored.readSecret(forKey: "test-pairing") == "fixture-token")
            #expect(try await empty.readSecret(forKey: "test-pairing") == nil)
        }
    }
#endif
