import BioCoachCoach
import Foundation
import SwiftUI

private struct MacBridgeHTTPTransport: CoachHTTPTransport {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard MacBridgeCoachProvider.isAllowedEndpoint(request.url) else {
            throw MacBridgeError.invalidEndpoint
        }
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 20
        urlRequest.setValue(request.authorization, forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = request.body
        let session = URLSession(
            configuration: .ephemeral,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw MacBridgeError.invalidResponse }
        return CoachHTTPResponse(statusCode: http.statusCode, body: data)
    }
}

struct MacBridgeSettingsView: View {
    let request: CoachingBriefRequest
    let offlineBrief: CoachingBriefResponse

    @State private var endpointText = ""
    @State private var secretText = ""
    @State private var tool: MacBridgeTool = .claude
    @State private var status: String?
    @State private var brief: CoachingBriefResponse?
    @State private var busy = false

    private let store = KeychainSecretStore()
    private let endpointKey = "mac-bridge-endpoint"
    private let secretKey = "mac-bridge-secret"

    var body: some View {
        Form {
            Section("Pair with your Mac") {
                Text(
                    "Credentials are stored in Keychain. Only redacted score summaries leave this iPhone. "
                        + "If your Mac is offline, your local brief stays available."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                TextField("Bridge URL (https://...)", text: $endpointText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Pairing secret (32+ chars)", text: $secretText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("Mac CLI", selection: $tool) {
                    Text("Claude").tag(MacBridgeTool.claude)
                    Text("Codex").tag(MacBridgeTool.codex)
                }
                Button("Save Pairing") { Task { await savePairing() } }
                    .disabled(endpointText.isEmpty || secretText.isEmpty || busy)
                Button("Unpair Mac", role: .destructive) { Task { await unpair() } }
                    .disabled(busy)
                Button("Ask Mac Bridge") { Task { await askBridge() } }
                    .disabled(busy)
            }
            Section("Coaching") {
                Text((brief ?? offlineBrief).oneNextAction).font(.headline)
                Text((brief ?? offlineBrief).explanation)
                if let status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Mac Subscription Bridge")
        .task { await loadSavedEndpoint() }
    }

    private func loadSavedEndpoint() async {
        do {
            if let saved = try await store.readSecret(forKey: endpointKey) {
                endpointText = saved
            }
        } catch {
            status = "Could not read saved bridge settings."
        }
    }

    private func savePairing() async {
        let trimmed = endpointText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), MacBridgeCoachProvider.isAllowedEndpoint(url) else {
            status = MacBridgeError.invalidEndpoint.errorDescription
            return
        }
        guard secretText.utf8.count >= MacBridgeService.minimumSecretByteCount else {
            status = MacBridgeError.invalidPairingSecret.errorDescription
            return
        }
        do {
            try await store.saveSecret(trimmed, forKey: endpointKey)
            try await store.saveSecret(secretText, forKey: secretKey)
            secretText = ""
            status = "Mac Bridge pairing saved in Keychain."
        } catch {
            status = "Could not save Mac Bridge credentials."
        }
    }

    private func unpair() async {
        do {
            try await store.deleteSecret(forKey: endpointKey)
            try await store.deleteSecret(forKey: secretKey)
            endpointText = ""
            secretText = ""
            brief = nil
            status = "Mac Bridge unpaired."
        } catch {
            status = "Could not remove pairing credentials."
        }
    }

    private func askBridge() async {
        busy = true
        defer { busy = false }
        let trimmed = endpointText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), MacBridgeCoachProvider.isAllowedEndpoint(url) else {
            brief = nil
            status = MacBridgeError.invalidEndpoint.errorDescription
            return
        }
        let provider = MacBridgeCoachProvider(
            endpointURL: url,
            tool: tool,
            secretStore: store,
            secretKey: secretKey,
            transport: MacBridgeHTTPTransport()
        )
        let result = await provider.generateDailyBriefOrFallback(
            request: request,
            fallback: offlineBrief
        )
        brief = result.brief
        status = result.error?.errorDescription
    }
}
