import BioCoachCoach

actor CoachTestSecretStore: SecretStoreProtocol {
    private var values: [String: String] = [:]

    func saveSecret(_ value: String, forKey key: String) {
        values[key] = value
    }

    func readSecret(forKey key: String) -> String? {
        values[key]
    }

    func deleteSecret(forKey key: String) {
        values.removeValue(forKey: key)
    }
}
