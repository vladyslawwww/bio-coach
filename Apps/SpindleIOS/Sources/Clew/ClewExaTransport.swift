import Foundation
import SpindleClew

struct ClewExaTransport: ClewHTTPTransport {
    func send(_ request: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        guard request.url.absoluteString == "https://api.exa.ai/search", request.method == "POST" else {
            throw BYOKClewError.invalidEndpoint
        }
        var upload = URLRequest(url: request.url, timeoutInterval: 25)
        upload.httpMethod = request.method
        upload.httpBody = request.body
        upload.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in request.headers {
            upload.setValue(value, forHTTPHeaderField: field)
        }
        let session = URLSession(
            configuration: .ephemeral,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: upload)
        guard let http = response as? HTTPURLResponse else { throw BYOKClewError.invalidResponse }
        guard (200 ..< 300).contains(http.statusCode) else {
            return ClewHTTPResponse(statusCode: http.statusCode, body: Data())
        }
        var body = Data()
        for try await byte in bytes {
            guard body.count < 262_144 else { throw BYOKClewError.invalidResponse }
            body.append(byte)
        }
        return ClewHTTPResponse(statusCode: http.statusCode, body: body)
    }
}
