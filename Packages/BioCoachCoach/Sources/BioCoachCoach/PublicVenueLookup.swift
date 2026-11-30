public import BioCoachDomain
public import Foundation
#if canImport(FoundationNetworking)
    public import FoundationNetworking
#endif

/// Public facts allowed to cross the venue lookup boundary. No health, calendar, or photo fields exist.
public struct PublicVenueLookupRequest: Codable, Equatable, Sendable {
    public let venueName: String
    public let membershipName: String

    public init(venueName: String, membershipName: String) {
        self.venueName = venueName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.membershipName = membershipName.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct PublicMembershipEvidence: Codable, Equatable, Sendable {
    public let eligible: Bool?
    public let sourceURL: URL
    public let excerpt: String
    public let bookingURL: URL?

    public init(eligible: Bool?, sourceURL: URL, excerpt: String, bookingURL: URL? = nil) {
        self.eligible = eligible
        self.sourceURL = sourceURL
        self.excerpt = excerpt
        self.bookingURL = bookingURL
    }
}

public protocol PublicMembershipEvidenceSource: Sendable {
    func evidence(for request: PublicVenueLookupRequest) async throws -> [PublicMembershipEvidence]
}

public protocol PublicVenueHTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionPublicVenueHTTPTransport: PublicVenueHTTPTransport {
    public init() {}
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await URLSession.shared.data(for: request)
    }
}

/// Adapter for a public provider endpoint implementing this app's small JSON contract.
/// The endpoint receives only venueName and membershipName and returns evidence records.
public struct JSONPublicMembershipEvidenceSource: PublicMembershipEvidenceSource {
    private let endpoint: URL
    private let transport: any PublicVenueHTTPTransport

    public init(
        endpoint: URL,
        transport: any PublicVenueHTTPTransport = URLSessionPublicVenueHTTPTransport()
    ) throws {
        guard endpoint.scheme?.lowercased() == "https", endpoint.host != nil else {
            throw PublicVenueLookupError.insecureEndpoint
        }
        self.endpoint = endpoint
        self.transport = transport
    }

    public func evidence(for request: PublicVenueLookupRequest) async throws -> [PublicMembershipEvidence] {
        var httpRequest = URLRequest(url: endpoint)
        httpRequest.httpMethod = "POST"
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        httpRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        httpRequest.httpBody = try JSONEncoder().encode(request)
        let (data, response) = try await transport.data(for: httpRequest)
        guard let response = response as? HTTPURLResponse, (200 ..< 300).contains(response.statusCode) else {
            throw PublicVenueLookupError.invalidResponse
        }
        return try JSONDecoder().decode([PublicMembershipEvidence].self, from: data)
    }
}

public enum PublicVenueLookupError: Error, Sendable {
    case insecureEndpoint
    case invalidResponse
}

public struct MembershipEligibilityResult: Codable, Equatable, Sendable {
    public let eligibility: VenueMembershipEligibility
    public let evidence: [PublicMembershipEvidence]
    public let trustedBookingURL: URL?

    public init(
        request: PublicVenueLookupRequest,
        evidence: [PublicMembershipEvidence]
    ) {
        self.evidence = evidence
        let claims = Set(evidence.compactMap(\.eligible))
        let hasOnlyPublicEvidence = evidence.allSatisfy { $0.sourceURL.scheme?.lowercased() == "https" }
        if
            claims.count != 1 || evidence.isEmpty || evidence.contains(where: { $0.eligible == nil })
            || !hasOnlyPublicEvidence
        {
            eligibility = .uncertain
        } else {
            eligibility = claims.first == true ? .eligible : .ineligible
        }
        trustedBookingURL = Self.trustedBookingURL(evidence, sourceHost: evidence.first?.sourceURL.host)
    }

    private static func trustedBookingURL(
        _ evidence: [PublicMembershipEvidence],
        sourceHost: String?
    ) -> URL? {
        guard let sourceHost else { return nil }
        let hosts = Set(evidence.compactMap { item -> String? in
            guard item.eligible != nil, item.sourceURL.scheme?.lowercased() == "https" else { return nil }
            return item.sourceURL.host?.lowercased()
        })
        guard
            hosts.count == 1, let trustedHost = hosts.first,
            trustedHost == sourceHost.lowercased() else { return nil }
        return evidence.compactMap(\.bookingURL).first { url in
            url.scheme?.lowercased() == "https" && url.host?.lowercased() == trustedHost
        }
    }
}

public enum VenueBookingStatus: String, Codable, Equatable, Sendable {
    case notOffered
    case awaitingBooking
    case confirmedByUser
}

/// Booking handoff state is independent of an app calendar hold.
public struct VenueBookingHandoff: Codable, Equatable, Sendable {
    public let bookingURL: URL?
    public let status: VenueBookingStatus
    public let hasLocalCalendarHold: Bool

    public init(
        bookingURL: URL?,
        status: VenueBookingStatus = .notOffered,
        hasLocalCalendarHold: Bool = false
    ) {
        self.bookingURL = bookingURL
        self.status = status
        self.hasLocalCalendarHold = hasLocalCalendarHold
    }

    public func offering() -> Self {
        guard bookingURL != nil else { return self }
        return Self(
            bookingURL: bookingURL,
            status: .awaitingBooking,
            hasLocalCalendarHold: hasLocalCalendarHold
        )
    }

    public func confirmingByUser() -> Self {
        guard status == .awaitingBooking else { return self }
        return Self(
            bookingURL: bookingURL,
            status: .confirmedByUser,
            hasLocalCalendarHold: hasLocalCalendarHold
        )
    }
}

public struct MembershipEligibilityVerifier: Sendable {
    private let source: any PublicMembershipEvidenceSource

    public init(source: any PublicMembershipEvidenceSource) {
        self.source = source
    }

    public func verify(
        venueName: String,
        memberships: [String]
    ) async throws -> [MembershipEligibilityResult] {
        try await memberships.asyncMap { name in
            let request = PublicVenueLookupRequest(venueName: venueName, membershipName: name)
            return try await MembershipEligibilityResult(
                request: request,
                evidence: source.evidence(for: request)
            )
        }
    }
}

private extension Sequence {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async throws -> [T] {
        var values: [T] = []
        for element in self {
            try await values.append(transform(element))
        }
        return values
    }
}
