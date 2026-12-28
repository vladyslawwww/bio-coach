public import Foundation

/// One citation for a configured venue and membership claim.
public struct VenueMembershipEvidence: Codable, Equatable, Sendable {
    public let eligibility: VenueMembershipEligibility
    public let sourceURL: URL
    public let excerpt: String
    public let bookingURL: URL?
    public let isAutomaticDirectoryRefresh: Bool?

    public init(
        eligibility: VenueMembershipEligibility,
        sourceURL: URL,
        excerpt: String,
        bookingURL: URL? = nil,
        isAutomaticDirectoryRefresh: Bool? = nil
    ) throws {
        let cleanedExcerpt = excerpt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            sourceURL.scheme?.lowercased() == "https", let sourceHost = sourceURL.host?.lowercased(),
            !cleanedExcerpt.isEmpty
        else {
            throw DomainValidationError.invalidMembershipEvidence
        }
        if let bookingURL {
            guard
                bookingURL.scheme?.lowercased() == "https",
                bookingURL.host?.lowercased() == sourceHost
            else {
                throw DomainValidationError.invalidMembershipEvidence
            }
        }
        self.eligibility = eligibility
        self.sourceURL = sourceURL
        self.excerpt = cleanedExcerpt
        self.bookingURL = bookingURL
        self.isAutomaticDirectoryRefresh = isAutomaticDirectoryRefresh
    }
}

/// Resolves manually reviewed sources conservatively; a missing or contradictory claim is uncertain.
public struct VenueMembershipEvidenceAssessment: Codable, Equatable, Sendable {
    public let evidence: [VenueMembershipEvidence]

    public init(evidence: [VenueMembershipEvidence]) {
        self.evidence = evidence
    }

    public var eligibility: VenueMembershipEligibility {
        guard
            !evidence.isEmpty,
            evidence.allSatisfy({ $0.eligibility != .uncertain }) else { return .uncertain }
        let claims = Set(evidence.map(\.eligibility))
        guard claims.count == 1 else { return .uncertain }
        return claims.first ?? .uncertain
    }

    public var trustedBookingURL: URL? {
        guard eligibility == .eligible else { return nil }
        return evidence.compactMap(\.bookingURL).first
    }
}

/// Stable identity for one membership booking on a particular local venue activity.
public struct VenueBookingIdentity: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let venueID: String
    public let activityID: String
    public let membershipID: String

    public var id: String {
        "\(venueID):\(activityID):\(membershipID)"
    }

    public init(venueID: String, activityID: String, membershipID: String) throws {
        let values = [venueID, activityID, membershipID].map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard values.allSatisfy({ !$0.isEmpty && !$0.contains(":") }) else {
            throw DomainValidationError.invalidVenueBookingIdentity
        }
        self.venueID = values[0]
        self.activityID = values[1]
        self.membershipID = values[2]
    }
}

public enum VenueBookingStatus: String, Codable, Equatable, Sendable {
    case notOffered
    case awaitingBooking
    case confirmedByUser
}

/// Durable handoff state; a local calendar event id does not represent booking confirmation.
public struct VenueBookingHandoff: Codable, Equatable, Sendable, Identifiable {
    public let identity: VenueBookingIdentity
    public let sourceURL: URL
    public let bookingURL: URL
    public let status: VenueBookingStatus
    public let calendarHoldID: String?

    public var id: String {
        identity.id
    }

    public init(
        identity: VenueBookingIdentity,
        sourceURL: URL,
        bookingURL: URL,
        calendarHoldID: String? = nil
    ) throws {
        guard
            let sourceHost = sourceURL.host?.lowercased(),
            let bookingHost = bookingURL.host?.lowercased(),
            sourceURL.scheme?.lowercased() == "https",
            sourceHost == bookingHost,
            bookingURL.scheme?.lowercased() == "https"
        else {
            throw DomainValidationError.invalidMembershipEvidence
        }
        self.identity = identity
        self.sourceURL = sourceURL
        self.bookingURL = bookingURL
        status = .notOffered
        self.calendarHoldID = calendarHoldID
    }

    public func offering() -> Self {
        Self(
            uncheckedIdentity: identity,
            sourceURL: sourceURL,
            bookingURL: bookingURL,
            status: .awaitingBooking,
            calendarHoldID: calendarHoldID
        )
    }

    public func confirmingByUser() -> Self {
        guard status == .awaitingBooking else { return self }
        return Self(
            uncheckedIdentity: identity,
            sourceURL: sourceURL,
            bookingURL: bookingURL,
            status: .confirmedByUser,
            calendarHoldID: calendarHoldID
        )
    }

    private init(
        uncheckedIdentity identity: VenueBookingIdentity,
        sourceURL: URL,
        bookingURL: URL,
        status: VenueBookingStatus,
        calendarHoldID: String?
    ) {
        self.identity = identity
        self.sourceURL = sourceURL
        self.bookingURL = bookingURL
        self.status = status
        self.calendarHoldID = calendarHoldID
    }
}
