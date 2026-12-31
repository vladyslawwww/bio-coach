import BioCoachDomain
import Foundation

extension BYOKHarnessAgent {
    struct StepContext {
        let config: BYOKHarnessConfig
        let url: URL
        let systemPrompt: String
        let tools: [BYOKToolDefinition]

        func request(messages: [BYOKHarnessMessage]) throws -> CoachHTTPRequest {
            let body = try BYOKHarnessWireCodec.encodeRequestBody(
                config: config,
                systemPrompt: systemPrompt,
                messages: messages,
                tools: tools
            )
            return CoachHTTPRequest(
                url: url,
                headers: config.platform.headers(apiKey: config.apiKey),
                body: body
            )
        }
    }

    func sendStepWithFallback(
        context: inout StepContext,
        availableModels: [String],
        messages: [BYOKHarnessMessage],
        recordedActions: [CoachToolActionRecord],
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?
    ) async throws -> BYOKTurnResponse {
        do {
            return try await sendStepPreservingActions(
                context: context,
                messages: messages,
                recordedActions: recordedActions,
                onEvent: onEvent
            )
        } catch let error as BYOKCoachError {
            guard
                error.allowsGeminiFallback,
                context.config.platform == .gemini,
                let model = BYOKProviderDiagnostics.geminiFallbackModel(
                    from: availableModels,
                    excluding: context.config.model
                )
            else { throw error }
            // Keep the new model for this turn so its tool-call signatures stay with their origin.
            let config = BYOKHarnessConfig(
                platform: .gemini,
                model: model,
                apiKey: context.config.apiKey,
                reasoningEffort: context.config.reasoningEffort
            )
            guard let url = config.endpointURL() else { throw error }
            context = StepContext(
                config: config,
                url: url,
                systemPrompt: context.systemPrompt,
                tools: context.tools
            )
            await onEvent?(.switchedModel(model))
            return try await sendStepPreservingActions(
                context: context,
                messages: messages,
                recordedActions: recordedActions,
                onEvent: onEvent
            )
        }
    }

    private func sendStepPreservingActions(
        context: StepContext,
        messages: [BYOKHarnessMessage],
        recordedActions: [CoachToolActionRecord],
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?
    ) async throws -> BYOKTurnResponse {
        do {
            let response = try await responseTransport(for: context.config.platform, onEvent: onEvent)
                .sendProviderRequest(
                    context.request(messages: messages),
                    platform: context.config.platform,
                    onRetry: { attempt in await onEvent?(.retrying(attempt: attempt)) },
                    wait: waitForRetry
                )
            guard (200 ..< 300).contains(response.statusCode) else {
                throw BYOKCoachError.providerRejected(
                    statusCode: response.statusCode,
                    message: BYOKCoachError.extractProviderMessage(
                        from: response.body,
                        redacting: context.config.apiKey
                    )
                )
            }
            let turn = try BYOKHarnessWireCodec.decodeResponse(
                platform: context.config.platform,
                data: response.body
            )
            if let promptTokens = turn.promptTokens {
                await onEvent?(.cacheUsage(
                    model: context.config.model,
                    promptTokens: promptTokens,
                    cachedTokens: turn.cachedTokens
                ))
            }
            return turn
        } catch {
            if error is CancellationError || Task.isCancelled {
                guard !recordedActions.isEmpty else { throw CancellationError() }
                throw BYOKHarnessTurnError.cancelled(partialActions: recordedActions)
            }
            let underlying = BYOKCoachError(requestError: error)
            if !recordedActions.isEmpty {
                throw BYOKHarnessTurnError.failed(underlying: underlying, partialActions: recordedActions)
            }
            throw underlying
        }
    }

    private func responseTransport(
        for platform: BYOKPlatform,
        onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?
    ) -> any CoachHTTPTransport {
        guard let streaming = transport as? any CoachHTTPStreamingTransport else {
            return transport
        }
        if platform == .gemini {
            return BYOKGeminiStream(transport: streaming, onEvent: onEvent)
        }
        return BYOKChatCompletionStream(platform: platform, transport: streaming, onEvent: onEvent)
    }
}
