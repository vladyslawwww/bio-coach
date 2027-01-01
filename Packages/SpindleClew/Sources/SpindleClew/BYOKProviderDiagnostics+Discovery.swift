import Foundation

public extension BYOKProviderDiagnostics {
    static func fetchModels(
        platform: BYOKPlatform,
        apiKey: String,
        transport: any ClewHTTPTransport
    ) async throws -> [BYOKModelDescriptor] {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: \.isNewline) else {
            throw BYOKClewError.missingKey
        }
        guard
            let url = BYOKHarnessConfig.modelsListURL(for: platform),
            BYOKHarnessConfig.isAllowedHarnessHost(url)
        else {
            throw BYOKClewError.invalidEndpoint
        }
        var models: [BYOKModelDescriptor] = []
        var nextToken: String?
        var seenTokens: Set<String> = []
        repeat {
            try Task.checkCancellation()
            let pageURL = try modelPageURL(base: url, pageToken: nextToken)
            let root = try await fetchModelPage(
                url: pageURL,
                platform: platform,
                key: key,
                transport: transport
            )
            models.append(contentsOf: parseModels(root: root, platform: platform))
            nextToken = platform == .gemini ? root.objectValue?["nextPageToken"]?.stringValue : nil
            if let nextToken, !nextToken.isEmpty {
                guard seenTokens.count < 19, seenTokens.insert(nextToken).inserted else {
                    throw BYOKClewError.invalidResponse
                }
            }
        } while
            nextToken?.isEmpty == false

        guard platform == .gemini else {
            return models
        }
        var seenModels: Set<String> = []
        return sortGeminiModels(models.filter { seenModels.insert($0.id).inserted })
    }

    private static func modelPageURL(base: URL, pageToken: String?) throws -> URL {
        guard let pageToken else { return base }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw BYOKClewError.invalidEndpoint
        }
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(
            name: "pageToken",
            value: pageToken
        )]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(
            of: "+",
            with: "%2B"
        )
        guard let url = components.url else { throw BYOKClewError.invalidEndpoint }
        return url
    }

    private static func fetchModelPage(
        url: URL,
        platform: BYOKPlatform,
        key: String,
        transport: any ClewHTTPTransport
    ) async throws -> BYOKJSONValue {
        let request = ClewHTTPRequest(url: url, method: "GET", headers: platform.headers(apiKey: key))
        let response = try await transport.sendProviderRequest(request, platform: platform)
        guard (200 ..< 300).contains(response.statusCode) else {
            throw BYOKClewError.providerRejected(
                statusCode: response.statusCode,
                message: BYOKClewError.extractProviderMessage(from: response.body, redacting: key)
            )
        }
        return try JSONDecoder().decode(BYOKJSONValue.self, from: response.body)
    }
}
