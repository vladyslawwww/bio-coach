import SpindleCoach
import SwiftUI

struct CoachExaSettings: View {
    static let groundingKey = "spindle.byok.gemini.grounding"
    private static let keyName = "spindle.byok.exa.apiKey"
    let store: CoachHarnessStore
    @AppStorage(Self.groundingKey) private var usesGoogleSearch = false
    @State private var key = ""
    @State private var status: String?
    @State private var isSaved = false

    var body: some View {
        Section("Web search") {
            Toggle("Gemini Google Search", isOn: $usesGoogleSearch)
            SecureField("Exa API key", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save Exa key") { Task { await saveKey() } }
                .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if isSaved {
                Button("Test with a public query") { Task { await testKey() } }
                Button("Remove Exa key", role: .destructive) { Task { await removeKey() } }
            }
            if let status {
                Text(status).foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .task { isSaved = await Self.readKey(store) != nil }
    }

    static func readKey(_ store: CoachHarnessStore) async -> String? {
        do { return try await store.secrets.readSecret(forKey: keyName) } catch { return nil }
    }

    private func saveKey() async {
        do {
            try await store.secrets.saveSecret(
                key.trimmingCharacters(in: .whitespacesAndNewlines),
                forKey: Self.keyName
            )
            key = ""
            isSaved = true
            status = "Exa key saved."
        } catch { status = "Could not save the Exa key." }
    }

    private func removeKey() async {
        do {
            try await store.secrets.deleteSecret(forKey: Self.keyName)
            isSaved = false
            status = "Exa key removed."
        } catch { status = "Could not remove the Exa key." }
    }

    private func testKey() async {
        guard let key = await Self.readKey(store) else { return }
        do {
            _ = try await ExaSearchClient(transport: CoachExaTransport()).search(
                "strength training research",
                key: key
            )
            status = "Exa connected."
        } catch { status = "Could not connect to Exa." }
    }
}
