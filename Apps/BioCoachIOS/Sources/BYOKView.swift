import BioCoachCoach
import BioCoachPersistence
import Foundation
import SwiftUI

struct BYOKURLSessionTransport: CoachHTTPTransport {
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

extension BYOKPlatform {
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
    let starterReview: StarterWeekReviewContext?
    @State var proposedStarterUpdate: StarterWeekReview?
    @State var starterReviewStatus: String?
    @State var key = ""
    @State var status: String?
    @State var brief: CoachingBriefResponse?
    @State var busy = false
    @State var platform = BYOKPlatform.openAI
    @State var authorization: CoachProviderAuthorization?
    @State var sharesScoreBands = false
    @State var sharesTrainingContext = false
    @State var approvesFallback = false
    @State var maximumRequestCost = ""
    @State var estimatedMaximumCost = ""
    let store = KeychainSecretStore.shared
    var authorizationStore: KeychainCoachAuthorizationStore {
        KeychainCoachAuthorizationStore(secrets: store)
    }

    var body: some View {
        Form {
            Section("Provider") {
                Picker("AI Provider", selection: $platform) {
                    ForEach(BYOKPlatform.allCases, id: \.self) { platform in
                        Text(platform.displayName).tag(platform)
                    }
                }
                Text(
                    "Your key is stored in Keychain. Requests send only the information you approve below "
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
            Section("Sharing and budget") {
                Toggle("Share score bands with this provider", isOn: $sharesScoreBands)
                    .accessibilityIdentifier(AccessibilityID.byokScorePermission)
                Toggle("Share training stimulus and equipment", isOn: $sharesTrainingContext)
                    .accessibilityIdentifier(AccessibilityID.byokTrainingContextPermission)
                Text("Exercise suggestions send only the requested movement and available equipment.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Toggle("Approve this provider as a fallback", isOn: $approvesFallback)
                    .disabled(!sharesScoreBands && !sharesTrainingContext)
                    .accessibilityIdentifier(AccessibilityID.byokFallbackPermission)
                TextField("Maximum cost per request (USD)", text: $maximumRequestCost)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier(AccessibilityID.byokMaximumCost)
                Button(sharesScoreBands || sharesTrainingContext ? "Save Permission" : "Revoke Permission") {
                    run(saveAuthorization)
                }
                .accessibilityIdentifier(AccessibilityID.byokSavePermission)
                TextField("Estimated maximum cost for this request (USD)", text: $estimatedMaximumCost)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier(AccessibilityID.byokRequestEstimate)
                Text(
                    "Enter a conservative estimate; provider billing can differ. Fallback shares score bands "
                        + "only when its permission and ceiling cover the estimate."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .disabled(busy)
            Section("Coaching") {
                Text((brief ?? offlineBrief).oneNextAction).font(.headline)
                Text((brief ?? offlineBrief).explanation)
                if let status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
            starterReviewSection
        }
        .navigationTitle("AI Coaching")
        .task { await loadAuthorization() }
        .onChange(of: platform) {
            key = ""
            brief = nil
            status = nil
            proposedStarterUpdate = nil
            starterReviewStatus = nil
            Task { await loadAuthorization() }
        }
    }
}

extension BYOKPlatform {
    var backendKind: CoachBackendKind {
        switch self {
        case .openAI: .byokOpenAI
        case .anthropic: .byokAnthropic
        case .gemini: .byokGemini
        }
    }
}
