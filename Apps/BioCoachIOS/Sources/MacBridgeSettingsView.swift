import SwiftUI

struct MacBridgeSettingsView: View {
    let store: DailyCoachStore
    @State private var endpointDraft = ""
    @State private var tokenDraft = ""

    var body: some View {
        Section("Mac Bridge") {
            if let status = store.macBridge.status {
                Text(status)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.macBridgeStatus)
            }
            pairingFields
            if store.macBridge.endpoint != nil {
                requestControls
            }
        }
        .disabled(store.macBridge.isManaging)
        .task {
            await store.macBridge.refreshPairing()
            endpointDraft = store.macBridge.endpoint ?? ""
        }
    }

    @ViewBuilder
    private var pairingFields: some View {
        Text("Enter the HTTPS address for your Mac and the token shown in its Mac Bridge menu.")
            .foregroundStyle(.secondary)
        TextField("Mac HTTPS address", text: $endpointDraft)
            .textContentType(.URL)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier(AccessibilityID.macBridgeEndpoint)
        SecureField("Pairing token", text: $tokenDraft)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier(AccessibilityID.macBridgeToken)
        Button(store.macBridge.endpoint == nil ? "Pair Mac" : "Update Pairing") {
            let endpoint = endpointDraft
            let token = tokenDraft
            Task {
                if await store.macBridge.pair(endpoint: endpoint, token: token) {
                    tokenDraft = ""
                }
            }
        }
        .disabled(endpointDraft.isEmpty || tokenDraft.isEmpty)
        .accessibilityIdentifier(AccessibilityID.saveMacBridgePairing)
        if store.macBridge.endpoint != nil {
            Button("Unpair Mac", role: .destructive) {
                Task {
                    await store.macBridge.unpair()
                    if store.macBridge.endpoint == nil {
                        endpointDraft = ""
                        tokenDraft = ""
                    }
                }
            }
            .accessibilityIdentifier(AccessibilityID.removeMacBridgePairing)
        }
    }

    @ViewBuilder
    private var requestControls: some View {
        if store.hasScoreBands {
            Text("Your Mac sends five score bands (low, medium, or high) to Claude Code.")
                .foregroundStyle(.secondary)
            Button("Send Score Bands to Mac") {
                Task { await store.macBridge.requestSuggestion() }
            }
            .accessibilityIdentifier(AccessibilityID.sendMacBridgeRequest)
        } else {
            Text("Add health or training history to use score bands.")
                .foregroundStyle(.secondary)
        }
        if let suggestion = store.macBridge.suggestion {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mac suggestion")
                    .font(.subheadline.bold())
                Text(suggestion.oneNextAction)
                    .font(.headline)
                Text(suggestion.explanation)
            }
            .accessibilityIdentifier(AccessibilityID.macBridgeSuggestion)
        }
    }
}
