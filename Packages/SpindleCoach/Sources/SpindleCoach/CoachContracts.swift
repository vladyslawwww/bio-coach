import Foundation

/// Protocol boundary for Keychain secret storage (never UserDefaults).
public protocol SecretStoreProtocol: Sendable {
    func saveSecret(_ value: String, forKey key: String) async throws
    func readSecret(forKey key: String) async throws -> String?
    func deleteSecret(forKey key: String) async throws
}

/// Removes email addresses from text.
public struct PrivacyRedactor: Sendable {
    public init() {}

    public func redact(_ text: String) -> String {
        let emailPattern = #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#
        return text.replacingOccurrences(
            of: emailPattern,
            with: "[REDACTED_EMAIL]",
            options: .regularExpression
        )
    }
}
