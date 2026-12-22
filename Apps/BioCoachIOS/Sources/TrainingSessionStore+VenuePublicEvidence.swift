import BioCoachCoach
import BioCoachDomain
import Foundation

@MainActor
extension TrainingSessionStore {
    /// FAC-47: proactively refresh membership evidence from configured official public directories.
    ///
    /// Runs automatically during normal venue planning; no per-call prompt. Only venue name, membership
    /// name, and the user-configured public HTTPS directory URL are used. No health, calendar, photo, or
    /// other private data is sent. Verified and uncertain citations are preserved; unreachable sources
    /// produce an explicit labeled fallback. No-op unless live, not saving, not loading.
    @discardableResult
    func refreshVenuePublicEvidence(
        venueIDs: Set<String>? = nil,
        membershipIDs: Set<String>? = nil,
        reader: PublicMembershipDirectoryReader = PublicMembershipDirectoryReader()
    ) async -> VenuePublicEvidenceRefreshResult {
        let current = state.venuePreferences
        guard state.mode == .live, !state.isSaving, !state.isLoading else {
            return VenuePublicEvidenceRefreshResult(preferences: current, outcomes: [])
        }

        let result = await VenuePublicEvidenceRefresher(reader: reader).refresh(
            preferences: current,
            venueIDs: venueIDs,
            membershipIDs: membershipIDs
        )

        guard
            !Task.isCancelled,
            state.venuePreferences == current,
            state.mode == .live,
            !state.isSaving,
            !state.isLoading
        else { return VenuePublicEvidenceRefreshResult(preferences: state.venuePreferences, outcomes: []) }

        if result.preferences != current {
            await coordinator.updateVenuePreferences(result.preferences)
        }

        let blockingLabels = Set(
            result.outcomes.compactMap { outcome -> String? in
                guard case let .fallback(reason) = outcome.result, reason.isBlocking else { return nil }
                return reason.label
            }
        )
        venuePublicEvidenceNotice = blockingLabels.isEmpty ? nil : blockingLabels.sorted()
            .joined(separator: " ")

        return result
    }
}
