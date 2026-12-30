import BioCoachCoach
import Foundation

extension BYOKHarnessURLSessionTransport: CoachHTTPStreamingTransport {
    func sendEvents(
        _ request: CoachHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> CoachHTTPResponse {
        let urlRequest = try makeURLRequest(request)
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw BYOKCoachError.invalidResponse }

        var errorBody = Data()
        if (200 ..< 300).contains(http.statusCode) {
            for try await line in bytes.lines where line.hasPrefix("data:") {
                try Task.checkCancellation()
                let payload = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
                if !payload.isEmpty {
                    try await receive(Data(payload.utf8))
                }
            }
        } else {
            for try await byte in bytes {
                errorBody.append(byte)
                if errorBody.count >= 65536 {
                    break
                }
            }
        }
        return CoachHTTPResponse(
            statusCode: http.statusCode,
            body: errorBody,
            retryAfter: http.value(forHTTPHeaderField: "Retry-After")
        )
    }
}
