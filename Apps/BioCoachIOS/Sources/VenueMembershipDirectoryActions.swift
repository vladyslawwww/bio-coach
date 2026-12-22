import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension VenueMembershipEvidenceEditor {
    func presentPublicSearch() {
        do {
            searchURL = try PublicVenueSearchURLBuilder.searchURL(
                venueName: venue.name,
                membershipName: membership.name
            )
            isSearchPresented = true
        } catch {
            statusMessage = "Could not open public search."
        }
    }

    func readOfficialDirectory() {
        guard let directoryURL = validatedDirectoryURL() else { return }
        persistDirectoryURL(directoryURL)
        isReadingDirectory = true
        statusMessage = "Reading the configured public directory…"
        Task { @MainActor in await performDirectoryRead(directoryURL) }
    }

    func validatedDirectoryURL() -> URL? {
        let value = sourceURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value) else {
            statusMessage = "Enter the HTTPS URL of an official public directory."
            return nil
        }
        do {
            try PublicMembershipDirectoryReader.validateDirectoryURL(url)
            return url
        } catch {
            statusMessage = "Use an official HTTPS directory URL without credentials or query values."
            return nil
        }
    }

    func persistDirectoryURL(_ directoryURL: URL) {
        var directories = venue.membershipDirectoryURLByMembershipID ?? [:]
        directories[membership.id] = directoryURL.absoluteString
        venue.membershipDirectoryURLByMembershipID = directories
        onPersist()
    }

    @MainActor
    func performDirectoryRead(_ directoryURL: URL) async {
        defer { isReadingDirectory = false }
        do {
            let evidence = try await PublicMembershipDirectoryReader().read(
                directoryURL: directoryURL,
                venueName: venue.name,
                membershipName: membership.name
            )
            saveDirectoryEvidence(evidence)
            if evidence.eligibility == .uncertain {
                statusMessage = "Access is uncertain; page terms did not establish this venue or membership."
            } else {
                statusMessage = "Page read and saved with its source and excerpt."
            }
        } catch let error as PublicDirectoryReadError {
            statusMessage = directoryReadFailureMessage(for: error)
        } catch {
            statusMessage = "Could not verify this page. Use Search public web or save a source you reviewed."
        }
    }

    @MainActor
    func saveDirectoryEvidence(_ evidence: VenueMembershipEvidence) {
        var records = venue.membershipEvidenceByMembershipID ?? [:]
        records[membership.id, default: []].append(evidence)
        venue.membershipEvidenceByMembershipID = records
        venue.eligibilityByMembershipID[membership.id] = venue.membershipEvidenceAssessment(
            for: membership.id
        ).eligibility
        excerpt = evidence.excerpt
        selectedEligibility = evidence.eligibility
        onPersist()
    }

    func directoryReadFailureMessage(for error: PublicDirectoryReadError) -> String {
        switch error {
        case .privateDestination:
            "That directory resolves to a private or local destination; it was not read."
        case .redirectRejected:
            "The directory redirected. Redirects are not followed; check its official URL."
        case .responseTooLarge:
            "The public page exceeds the reading limit. Use Search public web as a fallback."
        default:
            "Could not verify this page. Use Search public web or save a source you reviewed."
        }
    }
}
