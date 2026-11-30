public import BioCoachDomain
public import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

public protocol PublicHostResolving: Sendable {
    func addresses(for hostname: String) throws -> [String]
}

public struct SystemPublicHostResolver: PublicHostResolving {
    public init() {}

    public func addresses(for hostname: String) throws -> [String] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_flags = AI_ADDRCONFIG
        var head: UnsafeMutablePointer<addrinfo>?
        let result = hostname.withCString { getaddrinfo($0, nil, &hints, &head) }
        guard result == 0, let first = head else { throw PublicDirectoryReadError.hostResolutionFailed }
        defer { freeaddrinfo(first) }

        var values: [String] = []
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let current = cursor {
            if let address = current.pointee.ai_addr {
                let addressLength: socklen_t
                switch Int32(current.pointee.ai_family) {
                case AF_INET:
                    addressLength = socklen_t(MemoryLayout<sockaddr_in>.size)
                case AF_INET6:
                    addressLength = socklen_t(MemoryLayout<sockaddr_in6>.size)
                default:
                    cursor = current.pointee.ai_next
                    continue
                }
                var numericHost = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let nameResult = numericHost.withUnsafeMutableBufferPointer { buffer in
                    getnameinfo(
                        address,
                        addressLength,
                        buffer.baseAddress,
                        socklen_t(buffer.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                }
                if nameResult == 0 {
                    let bytes = numericHost.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    if let numericAddress = String(bytes: bytes, encoding: .utf8) {
                        values.append(numericAddress)
                    }
                }
            }
            cursor = current.pointee.ai_next
        }
        guard !values.isEmpty else { throw PublicDirectoryReadError.hostResolutionFailed }
        return Array(Set(values)).sorted()
    }
}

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
        membershipName: String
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
            excerpt: assessment.excerpt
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

private struct IPv4Address {
    let octets: [Int]

    init?(_ string: String) {
        let values = string.split(separator: ".")
        guard values.count == 4 else { return nil }
        let parsed = values.compactMap { Int($0) }
        guard parsed.count == 4, parsed.allSatisfy({ (0 ... 255).contains($0) }) else { return nil }
        octets = parsed
    }

    var isPublic: Bool {
        let first = octets[0]
        let second = octets[1]
        if first == 0 || first == 10 || first == 127 || first >= 224 {
            return false
        }
        if first == 100, (64 ... 127).contains(second) {
            return false
        }
        if first == 169, second == 254 {
            return false
        }
        if first == 172, (16 ... 31).contains(second) {
            return false
        }
        if first == 192, second == 0 || second == 168 {
            return false
        }
        if first == 198, second == 18 || second == 19 || second == 51 {
            return false
        }
        if first == 203, second == 0 {
            return false
        }
        return true
    }
}

private struct IPv6Address {
    let words: [UInt16]

    init?(_ string: String) {
        var address = in6_addr()
        let result = string.withCString { inet_pton(AF_INET6, $0, &address) }
        guard result == 1 else { return nil }
        words = withUnsafeBytes(of: address) { bytes in
            stride(from: 0, to: bytes.count, by: 2).map { index in
                UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1])
            }
        }
    }

    var isPublic: Bool {
        guard words.count == 8 else { return false }
        let isIPv4Mapped = words[0 ... 4].allSatisfy { $0 == 0 } && words[5] == 0xFFFF
        if isIPv4Mapped {
            let octets = [
                (words[6] >> 8) & 255,
                words[6] & 255,
                (words[7] >> 8) & 255,
                words[7] & 255,
            ]
            let address = octets.map(String.init).joined(separator: ".")
            return IPv4Address(address)?.isPublic == true
        }
        guard words[0] & 0xE000 == 0x2000 else { return false }
        if words[0] == 0x2001, words[1] <= 0x0020 {
            return false
        }
        if words[0] == 0x2001, words[1] == 0x0DB8 {
            return false
        }
        if words[0] == 0x2002 {
            return false
        }
        return true
    }
}
