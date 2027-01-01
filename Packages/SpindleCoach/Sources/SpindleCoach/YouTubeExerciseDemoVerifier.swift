public import Foundation

/// Boundary for bounded requests to YouTube's public oEmbed metadata endpoint.
public protocol YouTubeMetadataHTTPTransport: Sendable {
    func fetchMetadata(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse
}

public struct URLSessionYouTubeMetadataTransport: YouTubeMetadataHTTPTransport {
    private let transport: any PublicDirectoryHTTPTransport

    public init(transport: any PublicDirectoryHTTPTransport = URLSessionPublicDirectoryTransport()) {
        self.transport = transport
    }

    public func fetchMetadata(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse {
        try await transport.readPublicContent(from: url, maximumBytes: maximumBytes)
    }
}

public struct ExerciseDemoCandidate: Equatable, Sendable {
    public let exerciseName: String
    public let youtubeURL: String
    public let source: String

    public init(exerciseName: String, youtubeURL: String, source: String) {
        self.exerciseName = exerciseName
        self.youtubeURL = youtubeURL
        self.source = source
    }
}

/// Verifies exercise demonstrations using independently fetched public YouTube metadata.
public struct YouTubeExerciseDemoVerifier: Sendable {
    public static let maximumCandidates = 8
    public static let maximumMetadataBytes = 16384

    private let transport: any YouTubeMetadataHTTPTransport

    public init(transport: any YouTubeMetadataHTTPTransport = URLSessionYouTubeMetadataTransport()) {
        self.transport = transport
    }

    public func verifiedDemoURL(
        for exerciseID: String,
        candidates: [ExerciseDemoCandidate],
        preferredSources: [String]
    ) async -> String? {
        let expectedExercise = normalizedTokens(exerciseID)
        guard !expectedExercise.isEmpty else { return nil }

        var verified: [(source: String, url: String)] = []
        for candidate in candidates.prefix(Self.maximumCandidates) {
            guard
                normalizedTokens(candidate.exerciseName) == expectedExercise,
                isValidSource(candidate.source),
                let video = Self.normalizedYouTubeURL(candidate.youtubeURL),
                let metadataURL = Self.metadataURL(for: video)
            else { continue }

            do {
                let response = try await transport.fetchMetadata(
                    from: metadataURL,
                    maximumBytes: Self.maximumMetadataBytes
                )
                guard
                    response.statusCode == 200,
                    response.finalURL == metadataURL,
                    response.body.count <= Self.maximumMetadataBytes,
                    response.contentType?.lowercased().contains("application/json") == true
                else { continue }
                let metadata = try JSONDecoder().decode(YouTubeMetadata.self, from: response.body)
                guard
                    normalizedTokens(metadata.authorName) == normalizedTokens(candidate.source),
                    titleMatches(metadata.title, exercise: expectedExercise)
                else { continue }
                verified.append((metadata.authorName, video.absoluteString))
            } catch {
                continue
            }
        }

        for preferred in preferredSources where isValidSource(preferred) {
            if
                let match = verified
                    .first(where: { normalizedTokens($0.source) == normalizedTokens(preferred) })
            {
                return match.url
            }
        }
        return verified.first?.url
    }

    /// Accepts supported YouTube video URL forms and returns a canonical HTTPS watch URL.
    public static func normalizedYouTubeURL(_ value: String) -> URL? {
        guard
            let components = URLComponents(string: value),
            components.scheme?.lowercased() == "https",
            let host = components.host?.lowercased(),
            components.user == nil,
            components.password == nil,
            components.port == nil || components.port == 443,
            components.fragment == nil
        else { return nil }

        let identifier: String?
        switch host {
        case "youtube.com", "www.youtube.com", "m.youtube.com":
            guard components.path == "/watch" else { return nil }
            identifier = components.queryItems?.first(where: { $0.name == "v" })?.value
        case "youtu.be":
            let pathParts = components.path.split(separator: "/")
            guard pathParts.count == 1 else { return nil }
            identifier = pathParts.first.map(String.init)
        default:
            return nil
        }
        guard let identifier, isValidVideoID(identifier) else { return nil }
        var normalized = URLComponents()
        normalized.scheme = "https"
        normalized.host = "www.youtube.com"
        normalized.path = "/watch"
        normalized.queryItems = [URLQueryItem(name: "v", value: identifier)]
        return normalized.url
    }

    private static func metadataURL(for videoURL: URL) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.youtube.com"
        components.path = "/oembed"
        components.queryItems = [
            URLQueryItem(name: "url", value: videoURL.absoluteString),
            URLQueryItem(name: "format", value: "json"),
        ]
        return components.url
    }

    private static func isValidVideoID(_ value: String) -> Bool {
        value.count == 11 && value
            .allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    private func titleMatches(_ title: String, exercise: [String]) -> Bool {
        let titleTokens = normalizedTokens(title)
        guard !exercise.isEmpty, titleTokens.count >= exercise.count else { return false }
        return (0 ... titleTokens.count - exercise.count).contains { offset in
            Array(titleTokens[offset ..< offset + exercise.count]) == exercise
        }
    }

    private func isValidSource(_ source: String) -> Bool {
        let value = source.trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty && value.count <= 120 && !value.contains(where: \.isNewline)
    }

    private func normalizedTokens(_ value: String) -> [String] {
        value.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        ).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }
}

private struct YouTubeMetadata: Decodable {
    let title: String
    let authorName: String

    private enum CodingKeys: String, CodingKey {
        case title
        case authorName = "author_name"
    }
}
