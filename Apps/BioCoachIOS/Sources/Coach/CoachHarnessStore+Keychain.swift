import BioCoachCoach
import Foundation

extension CoachHarnessStore {
    func refreshKeyStatus() async {
        let target = platform
        let stored = await readStoredKey(for: target)
        guard platform == target else { return }
        hasAPIKey = stored != nil
    }

    func saveAPIKey(_ rawKey: String) async {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let target = platform
        do {
            try await secrets.saveSecret(trimmed, forKey: secretKey(for: target))
            guard platform == target else { return }
            discoveredModels = BYOKProviderDiagnostics.curatedCatalog(for: target)
            hasAPIKey = true
            errorMessage = nil
            await testConnection()
        } catch {
            errorMessage = "Could not save API key to Keychain."
        }
    }

    func removeAPIKey() async {
        let target = platform
        do {
            try await secrets.deleteSecret(forKey: secretKey(for: target))
            try await secrets.deleteSecret(forKey: target.rawValue)
            guard platform == target else { return }
            connectionCheckID = nil
            hasAPIKey = false
            connectionState = .idle
            discoveredModels = BYOKProviderDiagnostics.curatedCatalog(for: target)
        } catch {
            errorMessage = "Could not remove API key."
        }
    }

    func readStoredKey(for target: BYOKPlatform) async -> String? {
        if let value = await readSingleKey(secretKey(for: target)) {
            return value
        }
        return await readSingleKey(target.rawValue)
    }

    private func readSingleKey(_ key: String) async -> String? {
        do {
            let raw = try await secrets.readSecret(forKey: key)
            let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        } catch {
            return nil
        }
    }

    private func secretKey(for target: BYOKPlatform) -> String {
        "biocoach.byok.\(target.rawValue).apiKey"
    }
}
