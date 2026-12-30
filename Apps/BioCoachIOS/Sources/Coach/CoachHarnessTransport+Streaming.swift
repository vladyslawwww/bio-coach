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
            try await readSSEEvents(from: bytes, receive: receive)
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

    private func readSSEEvents(
        from bytes: URLSession.AsyncBytes,
        receive: @Sendable (Data) async throws -> Void
    ) async throws {
        var lineBuffer = Data()
        var eventLines: [String] = []

        func flushEvent() async throws {
            guard !eventLines.isEmpty else { return }
            let payload = eventLines.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            eventLines.removeAll(keepingCapacity: true)
            guard !payload.isEmpty, payload != "[DONE]" else { return }
            try await receive(Data(payload.utf8))
        }

        func handleLine(_ data: Data) async throws {
            var trimmed = data
            if trimmed.last == 0x0D {
                trimmed.removeLast()
            }
            guard let line = String(data: trimmed, encoding: .utf8) else { return }
            if line.isEmpty {
                try await flushEvent()
            } else if line.hasPrefix("data:") {
                let raw = line.dropFirst("data:".count)
                let content = raw.first == " " ? raw.dropFirst() : raw
                eventLines.append(String(content))
            }
        }

        for try await byte in bytes {
            try Task.checkCancellation()
            if byte == 0x0A {
                try await handleLine(lineBuffer)
                lineBuffer.removeAll(keepingCapacity: true)
            } else {
                lineBuffer.append(byte)
            }
        }
        if !lineBuffer.isEmpty {
            try await handleLine(lineBuffer)
        }
        try await flushEvent()
    }
}
