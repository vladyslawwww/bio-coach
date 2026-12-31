import BioCoachCoach
import Foundation

struct CoachExaTransport: CoachHTTPTransport {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard request.url.absoluteString == "https://api.exa.ai/search", request.method == "POST" else {
            throw BYOKCoachError.invalidEndpoint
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
        guard let http = response as? HTTPURLResponse else { throw BYOKCoachError.invalidResponse }
        guard (200 ..< 300).contains(http.statusCode) else {
            return CoachHTTPResponse(statusCode: http.statusCode, body: Data())
        }
        var body = Data()
        for try await byte in bytes {
            guard body.count < 262_144 else { throw BYOKCoachError.invalidResponse }
            body.append(byte)
        }
        return CoachHTTPResponse(statusCode: http.statusCode, body: body)
    }
}
