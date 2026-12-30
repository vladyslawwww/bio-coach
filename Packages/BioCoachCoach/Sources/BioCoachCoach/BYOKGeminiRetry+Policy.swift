import Foundation

enum BYOKGeminiRetry {
    static func minimumDelay(for result: Result<CoachHTTPResponse, any Error>) -> TimeInterval? {
        switch result {
        case let .success(response):
            return minimumDelay(for: response)
        case let .failure(error):
            guard let urlError = error as? URLError else { return nil }
            switch urlError.code {
            case .timedOut, .networkConnectionLost, .notConnectedToInternet,
                 .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .resourceUnavailable:
                return 0
            default:
                return nil
            }
        }
    }

    private static func minimumDelay(for response: CoachHTTPResponse) -> TimeInterval? {
        guard [408, 429, 500, 502, 503, 504].contains(response.statusCode) else { return nil }
        let details = errorDetails(from: response.body)
        if response.statusCode == 429, details.contains(where: isExhaustedQuota) {
            return nil
        }

        let retryInfoDelay = details.compactMap { detail -> TimeInterval? in
            guard
                detail["@type"]?.stringValue == "type.googleapis.com/google.rpc.RetryInfo",
                let value = detail["retryDelay"]?.stringValue,
                value.hasSuffix("s")
            else { return nil }
            return seconds(String(value.dropLast()))
        }.max() ?? 0
        return max(retryInfoDelay, headerDelay(response.retryAfter))
    }

    private static func errorDetails(from data: Data) -> [[String: BYOKJSONValue]] {
        do {
            let root = try JSONDecoder().decode(BYOKJSONValue.self, from: data)
            return root.objectValue?["error"]?.objectValue?["details"]?.arrayValue?
                .compactMap(\.objectValue) ?? []
        } catch {
            return []
        }
    }

    private static func isExhaustedQuota(_ detail: [String: BYOKJSONValue]) -> Bool {
        guard detail["@type"]?.stringValue == "type.googleapis.com/google.rpc.QuotaFailure" else {
            return false
        }
        let violations = detail["violations"]?.arrayValue ?? []
        return violations.contains { violation in
            let fields = violation.objectValue
            return fields?["quotaId"]?.stringValue?.lowercased().contains("perday") == true
                || fields?["quotaValue"]?.stringValue == "0"
                || fields?["quotaValue"]?.intValue == 0
        }
    }

    private static func headerDelay(_ header: String?) -> TimeInterval {
        guard let header else { return 0 }
        if let value = seconds(header.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return value
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return max(0, formatter.date(from: header)?.timeIntervalSinceNow ?? 0)
    }

    private static func seconds(_ text: String) -> TimeInterval? {
        guard let value = Double(text), value.isFinite, value >= 0 else { return nil }
        return value
    }
}
