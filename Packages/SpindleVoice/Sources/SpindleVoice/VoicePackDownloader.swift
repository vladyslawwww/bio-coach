public import Foundation
import Synchronization

public protocol VoicePackDownloading: Sendable {
    /// Returns a temporary file the caller owns. Progress runs from 0 to 1.
    func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}

public struct URLSessionVoicePackDownloader: VoicePackDownloading {
    private let session: URLSession

    public init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    public func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let observer = DownloadProgressObserver(progress: progress)
        let (file, response) = try await session.download(from: url, delegate: observer)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            try FileManager.default.removeItem(at: file)
            throw VoiceInputError.downloadFailed(status)
        }
        return file
    }
}

private final class DownloadProgressObserver: NSObject, URLSessionTaskDelegate {
    private let progress: @Sendable (Double) -> Void
    private let observation = Mutex<NSKeyValueObservation?>(nil)

    init(progress: @escaping @Sendable (Double) -> Void) {
        self.progress = progress
    }

    func urlSession(_: URLSession, didCreateTask task: URLSessionTask) {
        let report = progress
        let token = task.progress.observe(\.fractionCompleted) { value, _ in report(value.fractionCompleted) }
        observation.withLock { $0 = token }
    }
}
