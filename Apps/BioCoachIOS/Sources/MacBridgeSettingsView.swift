import BioCoachCoach
import SwiftUI

struct MacBridgeSettingsView: View {
    @State var store: MacBridgeStore
    @State private var endpointDraft = ""
    @State private var tokenDraft = ""

    var body: some View {
        Form {
            if let status = store.status {
                Text(status)
                    .foregroundStyle(.secondary)
            }
            pairingFields
            if store.endpoint != nil {
                requestControls
            }
        }
        .navigationTitle("Mac Bridge")
        .disabled(store.isManaging)
        .task {
            await store.refreshPairing()
            endpointDraft = store.endpoint ?? ""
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
        SecureField("Pairing token", text: $tokenDraft)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        Button(store.endpoint == nil ? "Pair Mac" : "Update Pairing") {
            let endpoint = endpointDraft
            let token = tokenDraft
            Task {
                if await store.pair(endpoint: endpoint, token: token) {
                    tokenDraft = ""
                }
            }
        }
        .disabled(endpointDraft.isEmpty || tokenDraft.isEmpty)
        if store.endpoint != nil {
            Button("Unpair Mac", role: .destructive) {
                Task {
                    await store.unpair()
                    if store.endpoint == nil {
                        endpointDraft = ""
                        tokenDraft = ""
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var requestControls: some View {
        if store.hasScoreBands {
            Text("Your Mac sends five score bands (low, medium, or high) to Claude Code.")
                .foregroundStyle(.secondary)
            Button("Send Score Bands to Mac") {
                Task { await store.requestSuggestion() }
            }
        } else {
            Text("Add health or training history to use score bands.")
                .foregroundStyle(.secondary)
        }
        if let suggestion = store.suggestion {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mac suggestion")
                    .font(.subheadline.bold())
                Text(suggestion.oneNextAction)
                    .font(.headline)
                Text(suggestion.explanation)
            }
        }
    }
}
