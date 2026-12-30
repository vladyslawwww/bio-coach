import Foundation

public extension BYOKCoachError {
    /// Concise, user-safe failure explanation suitable for display in Coach UI.
    func userFacingMessage(platformName: String) -> String {
        switch self {
        case .missingKey:
            return "Add your \(platformName) API key in settings to chat."
        case .invalidEndpoint:
            return "Invalid model name for \(platformName). Check AI Settings."
        case .invalidResponse:
            return "\(platformName) returned an unreadable response."
        case .requestFailed:
            return "Request failed. Check your API key, model name, and connection."
        case let .providerRejected(statusCode, detail):
            let suffix = detail.map { " \($0)" } ?? ""
            switch statusCode {
            case 401, 403:
                return "\(platformName) rejected the API key (HTTP \(statusCode)).\(suffix)"
            case 404:
                return "Model not found on \(platformName) (HTTP 404).\(suffix)"
            case 429:
                return "Rate limit or free-tier quota exceeded (HTTP 429).\(suffix)"
            case 500, 502, 503, 504:
                return "\(platformName) is unavailable (HTTP \(statusCode)). Try again shortly.\(suffix)"
            default:
                return "\(platformName) error (HTTP \(statusCode)).\(suffix)"
            }
        }
    }
}

extension BYOKCoachError {
    static func extractProviderMessage(from data: Data, redacting apiKey: String) -> String? {
        let root: BYOKJSONValue
        do {
            root = try JSONDecoder().decode(BYOKJSONValue.self, from: data)
        } catch {
            return nil
        }
        let raw = root.objectValue?["error"]?.objectValue?["message"]?.stringValue
            ?? root.objectValue?["message"]?.stringValue
        guard let raw else { return nil }
        let sanitized = apiKey.isEmpty ? raw : raw.replacingOccurrences(of: apiKey, with: "[redacted]")
        let compact = sanitized.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !compact.isEmpty else { return nil }
        return compact.count > 160 ? String(compact.prefix(157)) + "..." : compact
    }
}
