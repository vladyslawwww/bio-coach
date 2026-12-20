public import BioCoachDomain
public import Foundation

public struct PublicDirectoryHTTPResponse: Sendable {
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

public protocol PublicDirectoryHTTPTransport: Sendable {
    func readPublicContent(from url: URL, maximumBytes: Int) async throws -> PublicDirectoryHTTPResponse
}

public enum PublicDirectoryReadError: Error, Equatable, Sendable {
    case unsafeURL
    case privateDestination
    case hostResolutionFailed
    case redirectRejected
    case responseTooLarge
    case invalidResponse
    case unsupportedContentType
    case unreadableContent
}

/// Reads a user-configured public directory page and assesses only explicit, directly sourced claims.
public struct PublicMembershipDirectoryReader: Sendable {
    public static let defaultMaximumBytes = 128_000
    private let resolver: any PublicHostResolving
    private let transport: any PublicDirectoryHTTPTransport
    private let maximumBytes: Int

    public init(
        resolver: any PublicHostResolving = SystemPublicHostResolver(),
        transport: any PublicDirectoryHTTPTransport = URLSessionPublicDirectoryTransport(),
        maximumBytes: Int = defaultMaximumBytes
    ) {
        self.resolver = resolver
        self.transport = transport
        self.maximumBytes = max(1, maximumBytes)
    }

    public static func validateDirectoryURL(_ directoryURL: URL) throws {
        guard isSafePublicURL(directoryURL) else { throw PublicDirectoryReadError.unsafeURL }
    }

    public func read(
        directoryURL: URL,
        venueName: String,
        membershipName: String,
        isAutomaticDirectoryRefresh: Bool? = nil
    ) async throws -> VenueMembershipEvidence {
        try Self.validateDirectoryURL(directoryURL)
        guard
            let hostname = directoryURL.host,
            Self.isValidLookupName(venueName),
            Self.isValidLookupName(membershipName)
        else { throw PublicDirectoryReadError.unsafeURL }

        let addresses = try resolver.addresses(for: hostname)
        guard !addresses.isEmpty, addresses.allSatisfy(Self.isPublicIPAddress) else {
            throw PublicDirectoryReadError.privateDestination
        }

        let response = try await transport.readPublicContent(from: directoryURL, maximumBytes: maximumBytes)
        guard response.body.count <= maximumBytes else { throw PublicDirectoryReadError.responseTooLarge }
        guard response.statusCode != 300, !(300 ... 399).contains(response.statusCode) else {
            throw PublicDirectoryReadError.redirectRejected
        }
        guard (200 ... 299).contains(response.statusCode)
        else { throw PublicDirectoryReadError.invalidResponse }
        guard response.finalURL == directoryURL else { throw PublicDirectoryReadError.redirectRejected }
        guard Self.isSupportedContentType(response.contentType) else {
            throw PublicDirectoryReadError.unsupportedContentType
        }

        let assessment = try PublicDirectoryEvidenceAssessor.assess(
            body: response.body,
            contentType: response.contentType,
            venueName: venueName,
            membershipName: membershipName
        )
        return try VenueMembershipEvidence(
            eligibility: assessment.eligibility,
            sourceURL: directoryURL,
            excerpt: assessment.excerpt,
            isAutomaticDirectoryRefresh: isAutomaticDirectoryRefresh
        )
    }

    private static func isSafePublicURL(_ url: URL) -> Bool {
        guard
            url.scheme?.lowercased() == "https",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let host = components.host?.lowercased(),
            !host.isEmpty,
            components.user == nil,
            components.password == nil,
            components.query == nil,
            components.fragment == nil,
            components.port == nil || components.port == 443,
            !isLocalHostname(host)
        else { return false }
        return true
    }

    private static func isLocalHostname(_ hostname: String) -> Bool {
        hostname == "localhost" || hostname.hasSuffix(".localhost") ||
            hostname.hasSuffix(".local") || hostname.hasSuffix(".internal") ||
            hostname.hasSuffix(".lan") || hostname.hasSuffix(".home")
    }

    private static func isValidLookupName(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty && value.count <= 120 && !value.contains(where: \.isNewline)
    }

    private static func isPublicIPAddress(_ value: String) -> Bool {
        if let ipv4 = IPv4Address(value) {
            return ipv4.isPublic
        }
        if let ipv6 = IPv6Address(value) {
            return ipv6.isPublic
        }
        return false
    }

    private static func isSupportedContentType(_ value: String?) -> Bool {
        guard
            let mimeType = value?.split(separator: ";", maxSplits: 1).first?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        else {
            return false
        }
        return mimeType == "text/html" || mimeType == "text/plain" || mimeType == "application/json"
    }
}
