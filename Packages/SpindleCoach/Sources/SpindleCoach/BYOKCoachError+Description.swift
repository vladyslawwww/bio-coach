import Foundation

public extension BYOKCoachError {
    /// Concise, user-safe failure explanation suitable for display in Coach UI.
    func userFacingMessage(platformName: String) -> String {
        switch self {
        case .missingKey:
            "Add your \(platformName) API key in settings to chat."
        case .invalidEndpoint:
            "Invalid model name for \(platformName). Check AI Settings."
        case .invalidResponse:
            "\(platformName) returned an unreadable response."
        case .interruptedTool:
            "A tool stopped mid-action. Check its result before starting another request."
        case .requestTimedOut:
            "\(platformName) took too long to respond. Try again shortly."
        case .requestFailed:
            "Request failed. Check your API key, model name, and connection."
        case let .providerRejected(statusCode, detail):
            Self.rejectionMessage(statusCode: statusCode, detail: detail, platformName: platformName)
        }
    }

    private static func rejectionMessage(statusCode: Int, detail: String?, platformName: String) -> String {
        let suffix = detail.map { " \($0)" } ?? ""
        switch statusCode {
        case 200:
            return detail ?? "\(platformName) sent no answer."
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

extension BYOKCoachError {
    var allowsGeminiFallback: Bool {
        switch self {
        case .requestTimedOut, .providerRejected(statusCode: 503, message: _),
             .providerRejected(statusCode: 504, message: _):
            true
        default:
            false
        }
    }

    init(requestError error: any Error) {
        self = (error as? BYOKCoachError)
            ?? ((error as? URLError)?.code == .timedOut ? .requestTimedOut : .requestFailed)
    }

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
