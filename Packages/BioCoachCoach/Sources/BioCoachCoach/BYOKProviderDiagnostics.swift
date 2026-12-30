import Foundation

/// Live model discovery and non-destructive connection health check for OpenAI, Anthropic, and Gemini.
public enum BYOKProviderDiagnostics {
    public static func curatedCatalog(for platform: BYOKPlatform) -> [BYOKModelDescriptor] {
        BYOKHarnessConfig.suggestedModels(for: platform).map { modelID in
            BYOKModelDescriptor(
                id: modelID,
                displayName: modelID,
                isFreeTierFriendly: isFreeTierFriendly(modelID: modelID, platform: platform),
                supportsThinking: true
            )
        }
    }

    public static func testConnection(
        config: BYOKHarnessConfig,
        transport: any CoachHTTPTransport
    ) async -> BYOKConnectionCheckResult {
        let start = Date()
        do {
            let models = try await fetchModels(
                platform: config.platform,
                apiKey: config.apiKey,
                transport: transport
            )
            let latency = Int((Date().timeIntervalSince(start) * 1000).rounded())
            let usesCuratedCatalog = models.isEmpty && config.platform != .gemini
            let modelFound = usesCuratedCatalog || models.contains { $0.id == config.model }
            let recommended = modelFound
                ? nil
                : (models.first(where: \.isFreeTierFriendly)?.id ?? models.first?.id)
            let countLabel = models.isEmpty ? "Ready" : "\(models.count) models"
            let summary = modelFound
                ? "Connected · \(latency) ms · \(countLabel)"
                : "Connected · \(config.model) unavailable"
            let detail = models.isEmpty && !usesCuratedCatalog
                ? "Gemini returned no compatible chat models for this key."
                : recommended.map { "The selected model is unavailable for this key. Try \($0)." }
            return BYOKConnectionCheckResult(
                isConnected: true,
                latencyMs: latency,
                discoveredModels: usesCuratedCatalog ? curatedCatalog(for: config.platform) : models,
                summary: summary,
                detail: detail,
                recommendedModel: recommended
            )
        } catch let error as BYOKCoachError {
            return failedResult(
                platform: config.platform,
                start: start,
                detail: error.userFacingMessage(platformName: platformLabel(config.platform))
            )
        } catch {
            return failedResult(
                platform: config.platform,
                start: start,
                detail: "Check your internet connection and API key."
            )
        }
    }

    private static func failedResult(
        platform: BYOKPlatform,
        start: Date,
        detail: String
    ) -> BYOKConnectionCheckResult {
        BYOKConnectionCheckResult(
            isConnected: false,
            latencyMs: Int((Date().timeIntervalSince(start) * 1000).rounded()),
            discoveredModels: curatedCatalog(for: platform),
            summary: "Connection failed",
            detail: detail
        )
    }

    private static func platformLabel(_ platform: BYOKPlatform) -> String {
        switch platform {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        }
    }
}
