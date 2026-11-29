import SwiftUI

struct OpenAISettingsView: View {
    let store: DailyCoachStore
    @State private var keyDraft = ""

    var body: some View {
        Section("OpenAI") {
            Text("Your API key is stored in this device's Keychain.")
                .foregroundStyle(.secondary)
            if let status = store.openAIStatus {
                Text(status)
                    .accessibilityIdentifier(AccessibilityID.openAIStatus)
            }
            SecureField(store.hasOpenAIKey ? "Replacement API key" : "API key", text: $keyDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier(AccessibilityID.openAIKey)
            Button("Save Key") {
                Task {
                    if await store.saveOpenAIKey(keyDraft) {
                        keyDraft = ""
                    }
                }
            }
            .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier(AccessibilityID.saveOpenAIKey)
            if store.hasOpenAIKey {
                Button("Remove Key", role: .destructive) {
                    keyDraft = ""
                    Task { await store.removeOpenAIKey() }
                }
                .accessibilityIdentifier(AccessibilityID.removeOpenAIKey)
            }
            if store.hasScoreBands {
                Text(
                    "OpenAI receives five score bands: low, medium, or high. Charges may apply."
                )
                .foregroundStyle(.secondary)
                Button("Send Score Bands to OpenAI") {
                    Task { await store.requestOpenAISuggestion() }
                }
                .accessibilityIdentifier(AccessibilityID.sendOpenAIRequest)
            } else {
                Text("Add health or training history to use score bands.")
                    .foregroundStyle(.secondary)
            }
            if let suggestion = store.openAISuggestion {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OpenAI suggestion")
                        .font(.subheadline.bold())
                    Text(suggestion.oneNextAction)
                        .font(.headline)
                    Text(suggestion.explanation)
                }
            }
        }
        .disabled(store.isManagingOpenAI)
        .task { await store.refreshKeyStatus() }
    }
}
