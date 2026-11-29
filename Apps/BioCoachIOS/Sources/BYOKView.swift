import BioCoachCoach
import Foundation
import SwiftUI

private struct BYOKURLSessionTransport: CoachHTTPTransport {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard BYOKPlatform.allCases.contains(where: { $0.endpoint == request.url.absoluteString }) else {
            throw BYOKCoachError.invalidEndpoint
        }
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = "POST"
        for (field, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: field)
        }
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

private extension BYOKPlatform {
    var displayName: String {
        switch self {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        }
    }
}

struct BYOKView: View {
    let request: CoachingBriefRequest
    let offlineBrief: CoachingBriefResponse
    @State private var key = ""
    @State private var status: String?
    @State private var brief: CoachingBriefResponse?
    @State private var busy = false
    @State private var platform = BYOKPlatform.openAI
    private let store = KeychainSecretStore.shared

    var body: some View {
        Form {
            Section("Provider") {
                Picker("AI Provider", selection: $platform) {
                    ForEach(BYOKPlatform.allCases, id: \.self) { platform in
                        Text(platform.displayName).tag(platform)
                    }
                }
                Text(
                    "Your key is stored in Keychain. A request sends only low, medium, or high score buckets "
                        + "to \(platform.displayName) and may incur provider charges."
                )
                SecureField("API key", text: $key).textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save Key") { run(save) }
                    .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Remove Key", role: .destructive) { run(remove) }
                Button("Ask \(platform.displayName)") { run(ask) }
            }
            .disabled(busy)
            Section("Coaching") {
                Text((brief ?? offlineBrief).oneNextAction).font(.headline)
                Text((brief ?? offlineBrief).explanation)
                if let status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("AI Coaching")
        .onChange(of: platform) {
            key = ""
            brief = nil
            status = nil
        }
    }

    private func run(_ operation: @escaping @MainActor () async -> Void) {
        busy = true
        Task {
            defer { busy = false }
            await operation()
        }
    }

    private func save() async {
        do {
            try await store.saveSecret(
                key.trimmingCharacters(in: .whitespacesAndNewlines),
                forKey: platform.rawValue
            )
            key = ""
            status = "Key saved."
        } catch {
            status = "Could not save the key."
        }
    }

    private func remove() async {
        do {
            try await store.deleteSecret(forKey: platform.rawValue)
            key = ""
            brief = nil
            status = "Key removed."
        } catch {
            status = "Could not remove the key."
        }
    }

    private func ask() async {
        brief = nil
        do {
            guard let savedKey = try await store.readSecret(forKey: platform.rawValue) else {
                status = "Save a \(platform.displayName) API key to ask."
                return
            }
            brief = try await BYOKCoachProvider(
                platform: platform,
                apiKey: savedKey,
                transport: BYOKURLSessionTransport()
            ).generateDailyBrief(request: request)
            status = nil
        } catch {
            status = "\(platform.displayName) is unavailable. Your local action is shown."
        }
    }
}
