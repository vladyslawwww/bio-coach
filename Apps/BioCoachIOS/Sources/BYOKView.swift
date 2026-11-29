import BioCoachCoach
import Foundation
import SwiftUI

private struct OpenAITransport: CoachHTTPTransport {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard request.url.absoluteString == "https://api.openai.com/v1/chat/completions" else {
            throw BYOKCoachError.invalidEndpoint
        }
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = "POST"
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
        guard let http = response as? HTTPURLResponse else { throw BYOKCoachError.invalidResponse }
        return CoachHTTPResponse(statusCode: http.statusCode, body: data)
    }
}

struct BYOKView: View {
    let request: CoachingBriefRequest
    let offlineBrief: CoachingBriefResponse
    @State private var key = ""
    @State private var status: String?
    @State private var brief: CoachingBriefResponse?
    @State private var busy = false
    private let store = KeychainSecretStore.shared
    private let keyID = "openai"

    var body: some View {
        Form {
            Section("OpenAI") {
                Text(
                    "Your key is stored in Keychain. A request sends only low, medium, or high score buckets "
                        + "to OpenAI and may incur provider charges."
                )
                SecureField("API key", text: $key).textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save Key") { Task { await save() } }.disabled(key.isEmpty || busy)
                Button("Remove Key", role: .destructive) { Task { await remove() } }.disabled(busy)
                Button("Ask OpenAI") { Task { await ask() } }.disabled(busy)
            }
            Section("Coaching") {
                Text((brief ?? offlineBrief).oneNextAction).font(.headline)
                Text((brief ?? offlineBrief).explanation)
                if let status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("AI Coaching")
    }

    private func save() async {
        do {
            try await store.saveSecret(key, forKey: keyID)
            key = ""
            status = "Key saved."
        } catch {
            status = "Could not save the key."
        }
    }

    private func remove() async {
        do {
            try await store.deleteSecret(forKey: keyID)
            key = ""
            brief = nil
            status = "Key removed."
        } catch {
            status = "Could not remove the key."
        }
    }

    private func ask() async {
        busy = true
        defer { busy = false }
        do {
            guard let savedKey = try await store.readSecret(forKey: keyID) else {
                status = "Save an OpenAI key to ask. Your local action is below."
                return
            }
            brief = try await OpenAICoachProvider(apiKey: savedKey, transport: OpenAITransport())
                .generateDailyBrief(request: request)
            status = nil
        } catch { brief = nil; status = "OpenAI is unavailable. Your local action is shown." }
    }
}
