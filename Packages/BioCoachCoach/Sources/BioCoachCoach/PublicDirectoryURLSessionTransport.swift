public import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public struct URLSessionPublicDirectoryTransport: PublicDirectoryHTTPTransport {
    private let protocolClasses: [AnyClass]?

    public init() {
        protocolClasses = nil
    }

    init(protocolClasses: [AnyClass]) {
        self.protocolClasses = protocolClasses
    }

    public func readPublicContent(
        from url: URL,
        maximumBytes: Int
    ) async throws -> PublicDirectoryHTTPResponse {
        try await withCheckedThrowingContinuation { continuation in
            let request = BoundedDirectoryRequest(maximumBytes: maximumBytes, continuation: continuation)
            request.start(url: url, protocolClasses: protocolClasses)
        }
    }
}

private final class BoundedDirectoryRequest: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate,
    // SAFETY: State is initialized before task resume, then accessed by serial callbacks.
    @unchecked Sendable
{
    private let maximumBytes: Int
    private var continuation: CheckedContinuation<PublicDirectoryHTTPResponse, any Error>?
    private var response: HTTPURLResponse?
    private var data = Data()
    private var failure: PublicDirectoryReadError?
    private var session: URLSession?

    init(maximumBytes: Int, continuation: CheckedContinuation<PublicDirectoryHTTPResponse, any Error>) {
        self.maximumBytes = maximumBytes
        self.continuation = continuation
    }

    func start(url: URL, protocolClasses: [AnyClass]?) {
        let configuration = URLSessionConfiguration.ephemeral
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("text/html, text/plain, application/json", forHTTPHeaderField: "Accept")
        if url.host == "en.wikipedia.org" {
            request.setValue(
                "BioCoach/1.0 (https://github.com/vladyslawwww/bio-coach)",
                forHTTPHeaderField: "User-Agent"
            )
        }
        session?.dataTask(with: request).resume()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let httpResponse = response as? HTTPURLResponse else {
            failure = .invalidResponse
            completionHandler(.cancel)
            return
        }
        self.response = httpResponse
        if httpResponse.expectedContentLength > Int64(maximumBytes) {
            failure = .responseTooLarge
            completionHandler(.cancel)
        } else {
            completionHandler(.allow)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        guard data.count <= maximumBytes - chunk.count else {
            failure = .responseTooLarge
            dataTask.cancel()
            return
        }
        data.append(chunk)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        failure = .redirectRejected
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        defer {
            self.session?.finishTasksAndInvalidate()
            self.session = nil
            continuation = nil
        }
        guard let continuation else { return }
        if let failure {
            continuation.resume(throwing: failure)
        } else if error != nil {
            continuation.resume(throwing: PublicDirectoryReadError.invalidResponse)
        } else if let response {
            continuation.resume(returning: PublicDirectoryHTTPResponse(
                statusCode: response.statusCode,
                contentType: response.value(forHTTPHeaderField: "Content-Type"),
                finalURL: response.url,
                body: data
            ))
        } else {
            continuation.resume(throwing: PublicDirectoryReadError.invalidResponse)
        }
    }
}
