public import BioCoachDomain
import Foundation

/// FAC-47: proactively refresh venue membership evidence from configured official public directories.
///
/// Only venue name, membership name, and the user-configured public HTTPS directory URL are ever sent.
/// No health records, calendar details, photos, or other private data leave the device. Manual citations
/// are preserved. A fresh citation replaces the previous automatic citation from the same directory.
/// Eligibility uses `VenueMembershipEvidenceAssessment`. Sources that cannot be reached produce an
/// explicit labeled fallback instead of silently upgrading eligibility. Transport and privacy boundaries
/// are reused from `PublicMembershipDirectoryReader`; no separate transport is introduced.
public struct VenuePublicEvidenceRefresher: Sendable {
    private let reader: PublicMembershipDirectoryReader

    public init(reader: PublicMembershipDirectoryReader = PublicMembershipDirectoryReader()) {
        self.reader = reader
    }

    /// Refreshes eligible public evidence for configured official directories without any per-call prompt.
    public func refresh(
        preferences: TrainingVenuePreferences,
        venueIDs: Set<String>? = nil,
        membershipIDs: Set<String>? = nil
    ) async -> VenuePublicEvidenceRefreshResult {
        var outcomes: [VenuePublicEvidenceLookupOutcome] = []
        var venues: [TrainingVenueProfile] = []

        let consideredMemberships = preferences.memberships.filter { membership in
            membershipIDs?.contains(membership.id) ?? true
        }

        for venue in preferences.venues {
            if let venueIDs, !venueIDs.contains(venue.id) {
                venues.append(venue)
                continue
            }
            var updatedVenue = venue
            for membership in consideredMemberships {
                let lookup = await lookup(venue: venue, membership: membership)
                outcomes.append(
                    VenuePublicEvidenceLookupOutcome(
                        venueID: venue.id,
                        membershipID: membership.id,
                        result: lookup.result
                    )
                )
                if let evidence = lookup.evidence {
                    saveCitation(evidence, membershipID: membership.id, to: &updatedVenue)
                }
            }
            venues.append(updatedVenue)
        }

        var updated = preferences
        updated.venues = venues
        return VenuePublicEvidenceRefreshResult(preferences: updated, outcomes: outcomes)
    }

    private func lookup(
        venue: TrainingVenueProfile,
        membership: GymMembershipProfile
    ) async -> (result: VenuePublicEvidenceLookupResult, evidence: VenueMembershipEvidence?) {
        let configured = venue.membershipDirectoryURLByMembershipID?[membership.id]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !configured.isEmpty else {
            return (.fallback(.noConfiguredDirectory), nil)
        }
        guard let directoryURL = URL(string: configured) else {
            return (.fallback(.unsafeConfiguredDirectory), nil)
        }
        do {
            try PublicMembershipDirectoryReader.validateDirectoryURL(directoryURL)
        } catch {
            return (.fallback(.unsafeConfiguredDirectory), nil)
        }
        guard
            !venue.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !membership.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return (.fallback(.sourceUnreachable(.unsafeURL)), nil)
        }

        do {
            let evidence = try await reader.read(
                directoryURL: directoryURL,
                venueName: venue.name,
                membershipName: membership.name,
                isAutomaticDirectoryRefresh: true
            )
            return (.citation(evidence), evidence)
        } catch let error as PublicDirectoryReadError {
            return (.fallback(.sourceUnreachable(error)), nil)
        } catch {
            return (.fallback(.sourceUnreachable(.unreadableContent)), nil)
        }
    }

    private func saveCitation(
        _ evidence: VenueMembershipEvidence,
        membershipID: String,
        to venue: inout TrainingVenueProfile
    ) {
        var records = venue.membershipEvidenceByMembershipID ?? [:]
        let previous = records[membershipID] ?? []
        var list = previous.filter {
            $0.isAutomaticDirectoryRefresh != true || $0.sourceURL != evidence.sourceURL
        }
        list.append(evidence)
        guard list != previous else { return }
        records[membershipID] = list
        venue.membershipEvidenceByMembershipID = records
        venue.eligibilityByMembershipID[membershipID] = VenueMembershipEvidenceAssessment(evidence: list)
            .eligibility
    }
}

/// Result of a proactive public-evidence refresh for venue planning.
public struct VenuePublicEvidenceRefreshResult: Sendable, Equatable {
    public let preferences: TrainingVenuePreferences
    public let outcomes: [VenuePublicEvidenceLookupOutcome]

    public init(preferences: TrainingVenuePreferences, outcomes: [VenuePublicEvidenceLookupOutcome]) {
        self.preferences = preferences
        self.outcomes = outcomes
    }

    /// True when any outcome is a blocking fallback; saved evidence is unchanged for those memberships.
    public var hasBlockingFallback: Bool {
        outcomes.contains { outcome in
            guard case let .fallback(reason) = outcome.result else { return false }
            return reason.isBlocking
        }
    }
}

/// One membership lookup against one venue.
public struct VenuePublicEvidenceLookupOutcome: Sendable, Equatable {
    public let venueID: String
    public let membershipID: String
    public let result: VenuePublicEvidenceLookupResult

    public init(venueID: String, membershipID: String, result: VenuePublicEvidenceLookupResult) {
        self.venueID = venueID
        self.membershipID = membershipID
        self.result = result
    }
}

public enum VenuePublicEvidenceLookupResult: Sendable, Equatable {
    /// A verified or uncertain citation from an official public source.
    case citation(VenueMembershipEvidence)
    /// Explicit labeled fallback; saved evidence is unchanged and eligibility is not upgraded.
    case fallback(VenuePublicEvidenceFallback)
}

/// Labeled fallback when no official public source can be used.
public enum VenuePublicEvidenceFallback: Sendable, Equatable {
    /// No official public directory is configured for this venue and membership.
    case noConfiguredDirectory
    /// The configured directory is not a safe public HTTPS source; it was not read.
    case unsafeConfiguredDirectory
    /// A configured official source could not be reached or read; saved evidence stays as-is.
    case sourceUnreachable(PublicDirectoryReadError)

    /// `noConfiguredDirectory` is not a failure; saved evidence still applies.
    public var isBlocking: Bool {
        switch self {
        case .noConfiguredDirectory: false
        case .unsafeConfiguredDirectory, .sourceUnreachable: true
        }
    }

    /// Short, calm, user-visible fallback label.
    public var label: String {
        switch self {
        case .noConfiguredDirectory:
            "No official public directory configured; using saved evidence, otherwise uncertain."
        case .unsafeConfiguredDirectory:
            "Configured directory is not a safe public HTTPS source; not read, saved evidence unchanged."
        case .sourceUnreachable:
            "Official public source could not be reached; using saved evidence, otherwise uncertain."
        }
    }
}
