import BioCoachCoach
import Foundation

extension CoachHarnessStore {
    func refreshKeyStatus() async {
        do {
            let stored = try await secrets.readSecret(forKey: secretKey(for: platform))
            hasAPIKey = !(stored?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        } catch {
            hasAPIKey = false
        }
    }

    func saveAPIKey(_ rawKey: String) async {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try await secrets.saveSecret(trimmed, forKey: secretKey(for: platform))
            hasAPIKey = true
            errorMessage = nil
        } catch {
            errorMessage = "Could not save API key to Keychain."
        }
    }

    func removeAPIKey() async {
        do {
            try await secrets.deleteSecret(forKey: secretKey(for: platform))
            hasAPIKey = false
        } catch {
            errorMessage = "Could not remove API key."
        }
    }

    func readStoredKey() async -> String? {
        do {
            return try await secrets.readSecret(forKey: secretKey(for: platform))
        } catch {
            return nil
        }
    }

    private func secretKey(for platform: BYOKPlatform) -> String {
        "biocoach.byok.\(platform.rawValue).apiKey"
    }
}
