import BioCoachCoach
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
    @State private var authorization: CoachProviderAuthorization?
    @State private var sharesScoreBands = false
    @State private var sharesTrainingContext = false
    @State private var approvesFallback = false
    @State private var maximumRequestCost = ""
    @State private var estimatedMaximumCost = ""
    private let store = KeychainSecretStore.shared
    private var authorizationStore: KeychainCoachAuthorizationStore {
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
        }
        .navigationTitle("AI Coaching")
        .task { await loadAuthorization() }
        .onChange(of: platform) {
            key = ""
            brief = nil
            status = nil
            Task { await loadAuthorization() }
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
            guard let estimate = Decimal(string: estimatedMaximumCost, locale: .current), estimate >= 0 else {
                status = "Enter a request cost estimate to check the provider budget."
                return
            }
            guard let savedKey = try await store.readSecret(forKey: platform.rawValue) else {
                status = "Save a \(platform.displayName) API key to ask."
                return
            }
            let selected = BYOKCoachProvider(
                platform: platform,
                apiKey: savedKey,
                transport: BYOKURLSessionTransport()
            )
            let (grants, alternatives) = try await configuredFallbacks()
            let outcome = await CoachProviderRouter().generateDailyBrief(
                request: request,
                selected: selected,
                alternatives: alternatives,
                policy: CoachRoutingPolicy(
                    estimatedMaximumCost: estimate,
                    authorizations: grants
                )
            )
            brief = outcome.response
            status = outcome.backendKind == nil
                ? "Provider unavailable or not approved. Your local action is shown."
                : nil
        } catch {
            status = "\(platform.displayName) is unavailable. Your local action is shown."
        }
    }

    private func configuredFallbacks() async throws -> (
        grants: [CoachProviderAuthorization],
        providers: [any CoachProviderProtocol]
    ) {
        var grants: [CoachProviderAuthorization] = []
        var providers: [any CoachProviderProtocol] = []
        for candidate in BYOKPlatform.allCases {
            guard let grant = try await authorizationStore.authorization(for: candidate.backendKind) else {
                continue
            }
            grants.append(grant)
            guard
                candidate != platform,
                grant.approvedAsFallback,
                let candidateKey = try await store.readSecret(forKey: candidate.rawValue)
            else {
                continue
            }
            providers.append(BYOKCoachProvider(
                platform: candidate,
                apiKey: candidateKey,
                transport: BYOKURLSessionTransport()
            ))
        }
        return (grants, providers)
    }

    private func loadAuthorization() async {
        do {
            let grant = try await authorizationStore.authorization(for: platform.backendKind)
            authorization = grant
            sharesScoreBands = grant?.allowedCategories.contains(.scoreBands) == true
            sharesTrainingContext = grant?.allowedCategories.contains(.trainingContext) == true
            approvesFallback = grant?.approvedAsFallback == true
            maximumRequestCost = grant
                .map { NSDecimalNumber(decimal: $0.maximumRequestCost).stringValue } ?? ""
        } catch {
            authorization = nil
            sharesScoreBands = false
            sharesTrainingContext = false
            approvesFallback = false
            maximumRequestCost = ""
            status = "Could not read this provider's permission."
        }
    }

    private func saveAuthorization() async {
        do {
            guard sharesScoreBands || sharesTrainingContext else {
                try await authorizationStore.revoke(for: platform.backendKind)
                authorization = nil
                approvesFallback = false
                status = "Provider permission revoked."
                return
            }
            guard let cost = Decimal(string: maximumRequestCost, locale: .current), cost >= 0 else {
                status = "Enter a valid maximum request cost."
                return
            }
            let grant = CoachProviderAuthorization(
                backendKind: platform.backendKind,
                allowedCategories: Set([
                    sharesScoreBands ? CoachDataCategory.scoreBands : nil,
                    sharesTrainingContext ? CoachDataCategory.trainingContext : nil,
                ].compactMap(\.self)),
                maximumRequestCost: cost,
                approvedAsFallback: approvesFallback
            )
            try await authorizationStore.save(grant)
            authorization = grant
            status = "Provider sharing permission saved."
        } catch {
            status = "Could not save this provider's permission."
        }
    }
}

private extension BYOKPlatform {
    var backendKind: CoachBackendKind {
        switch self {
        case .openAI: .byokOpenAI
        case .anthropic: .byokAnthropic
        case .gemini: .byokGemini
        }
    }
}
