#if canImport(Security)
    import Foundation
    import Security

    public actor KeychainSecretStore: SecretStoreProtocol {
        typealias ItemLookup = @Sendable ([String: Any]) -> (OSStatus, Data?)

        public static let shared = KeychainSecretStore(lookup: systemLookup)
        private let lookup: ItemLookup

        init(lookup: @escaping ItemLookup) {
            self.lookup = lookup
        }

        public func saveSecret(_ value: String, forKey key: String) throws {
            let query = query(for: key)
            let attributes = [kSecValueData as String: Data(value.utf8)]
            var item: [String: Any] = query.merging(attributes) { _, value in value }
            #if os(iOS)
                item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            #endif

            let added = SecItemAdd(item as CFDictionary, nil)
            let status = added == errSecDuplicateItem
                ? SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
                : added
            guard status == errSecSuccess else { throw KeychainError.status(status) }
        }

        public func readSecret(forKey key: String) throws -> String? {
            var item = query(for: key)
            item[kSecReturnData as String] = true
            item[kSecMatchLimit as String] = kSecMatchLimitOne
            let (status, data) = lookup(item)
            if status == errSecItemNotFound {
                return nil
            }
            guard status == errSecSuccess else { throw KeychainError.status(status) }
            guard let data, let value = String(bytes: data, encoding: .utf8) else {
                throw KeychainError.invalidData
            }
            return value
        }

        public func deleteSecret(forKey key: String) throws {
            let status = SecItemDelete(query(for: key) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw KeychainError.status(status)
            }
        }

        private static func systemLookup(_ query: [String: Any]) -> (OSStatus, Data?) {
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? Data)
        }

        private func query(for key: String) -> [String: Any] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "io.github.vladyslawwww.spindle.coach",
                kSecAttrAccount as String: key,
            ]
        }

        private enum KeychainError: Error {
            case status(OSStatus)
            case invalidData
        }
    }
#endif

/// Stores each provider grant separately through the existing Keychain secret seam.
public actor KeychainCoachAuthorizationStore {
    private let secrets: any SecretStoreProtocol

    public init(secrets: any SecretStoreProtocol) {
        self.secrets = secrets
    }

    public func authorization(for backendKind: CoachBackendKind) async throws -> CoachProviderAuthorization? {
        guard let encoded = try await secrets.readSecret(forKey: key(for: backendKind)) else { return nil }
        return try JSONDecoder().decode(CoachProviderAuthorization.self, from: Data(encoded.utf8))
    }

    public func save(_ authorization: CoachProviderAuthorization) async throws {
        let data = try JSONEncoder().encode(authorization)
        guard let encoded = String(data: data, encoding: .utf8) else {
            throw BYOKCoachError.invalidResponse
        }
        try await secrets.saveSecret(encoded, forKey: key(for: authorization.backendKind))
    }

    public func revoke(for backendKind: CoachBackendKind) async throws {
        try await secrets.deleteSecret(forKey: key(for: backendKind))
    }

    private func key(for backendKind: CoachBackendKind) -> String {
        "coach.authorization.\(backendKind.rawValue)"
    }
}
