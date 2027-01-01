public import Foundation

public struct PublicWebResponse: Sendable {
    public let statusCode: Int
    public let contentType: String?
    public let finalURL: URL?
    public let body: Data

    public init(statusCode: Int, contentType: String?, finalURL: URL?, body: Data) {
        self.statusCode = statusCode
        self.contentType = contentType
        self.finalURL = finalURL
        self.body = body
    }
}

/// Reads one public page for Coach research without cookies, redirects or stored credentials.
public protocol PublicWebTransport: Sendable {
    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicWebResponse
}

public enum PublicWebError: Error, Equatable, Sendable {
    case unsafeURL
    case redirectRejected
    case responseTooLarge
    case invalidResponse
}
