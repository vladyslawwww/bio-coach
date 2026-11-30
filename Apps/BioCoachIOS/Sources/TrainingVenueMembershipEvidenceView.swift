import BioCoachCoach
import BioCoachDomain
import SafariServices
import SwiftUI

struct VenueMembershipLookupPanel: View {
    @Binding var venue: TrainingVenueProfile
    let memberships: [GymMembershipProfile]
    let onPersist: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Look up public access for each configured membership.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("Review the official source. Missing or conflicting claims stay uncertain.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(memberships) { membership in
                VenueMembershipEvidenceEditor(
                    venue: $venue,
                    membership: membership,
                    onPersist: onPersist
                )
            }
        }
        .padding(.vertical, 6)
    }
}

private struct VenueMembershipEvidenceEditor: View {
    @Binding var venue: TrainingVenueProfile
    let membership: GymMembershipProfile
    let onPersist: () -> Void
    @State private var sourceURLText = ""
    @State private var excerpt = ""
    @State private var bookingURLText = ""
    @State private var selectedEligibility = VenueMembershipEligibility.uncertain
    @State private var searchURL: URL?
    @State private var isSearchPresented = false
    @State private var statusMessage: String?
    @State private var activityIDOverride: String?

    private let newActivityOptions = [
        (id: "new-gym-session", title: "New gym session"),
        (id: "new-fitness-class", title: "New fitness class"),
        (id: "new-pool-session", title: "New pool session"),
        (id: "new-other-activity", title: "New other activity"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(membership.name.isEmpty ? "Unnamed membership" : membership.name)
                .font(.subheadline.weight(.semibold))
            Button("Search public web") { presentPublicSearch() }
                .disabled(venue.name.isEmpty || membership.name.isEmpty)
                .accessibilityIdentifier(AccessibilityID.trainingVerifyMembershipsButton)
            TextField("Official public source URL", text: $sourceURLText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(AccessibilityID.trainingVenuePublicSourceURL)
            TextField("Evidence excerpt from that source", text: $excerpt, axis: .vertical)
                .lineLimit(2 ... 4)
            Picker("What the source supports", selection: $selectedEligibility) {
                Text("Uncertain").tag(VenueMembershipEligibility.uncertain)
                Text("Eligible").tag(VenueMembershipEligibility.eligible)
                Text("Not eligible").tag(VenueMembershipEligibility.ineligible)
            }
            .accessibilityIdentifier(AccessibilityID.trainingEvidenceEligibilityPicker)
            TextField("Booking page on the same official site (optional)", text: $bookingURLText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
            Button("Save reviewed source") { saveEvidence() }
                .accessibilityIdentifier(AccessibilityID.trainingSaveMembershipEvidenceButton)
            if let statusMessage {
                Text(statusMessage).font(.footnote).foregroundStyle(.secondary)
            }
            evidenceSummary
            bookingHandoffSection
        }
        .sheet(isPresented: $isSearchPresented) {
            if let searchURL {
                PublicSearchBrowser(url: searchURL)
                    .ignoresSafeArea()
                    .accessibilityIdentifier(AccessibilityID.trainingPublicSearchBrowser)
            }
        }
        .padding(.vertical, 6)
    }

    private var savedEvidence: [VenueMembershipEvidence] {
        venue.membershipEvidenceByMembershipID?[membership.id] ?? []
    }

    private var assessment: VenueMembershipEvidenceAssessment {
        venue.membershipEvidenceAssessment(for: membership.id)
    }

    private var evidenceSummary: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Access: \(eligibilityLabel(assessment.eligibility))")
                .accessibilityIdentifier(AccessibilityID.trainingMembershipEligibilityResult)
            ForEach(savedEvidence.indices, id: \.self) { index in
                let item = savedEvidence[index]
                Link("Source: \(item.sourceURL.host ?? "Public source")", destination: item.sourceURL)
                    .accessibilityIdentifier(AccessibilityID.trainingMembershipEvidenceLink)
                Text(item.excerpt).font(.footnote).foregroundStyle(.secondary)
                Button("Remove source", role: .destructive) {
                    venue.removeMembershipEvidence(membershipID: membership.id, at: index)
                    onPersist()
                }
                .accessibilityIdentifier(AccessibilityID.trainingRemoveMembershipEvidenceButton)
            }
        }
    }

    @ViewBuilder
    private var bookingHandoffSection: some View {
        if let url = assessment.trustedBookingURL {
            Picker("Activity", selection: activityID) {
                ForEach(activityOptions, id: \.id) { option in
                    Text(option.title).tag(option.id)
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingBookingActivityPicker)
            if let handoff = currentHandoff {
                Link("Open reviewed booking page", destination: url)
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingLink)
                Text(handoff.status == .confirmedByUser ? "Booking confirmed by you" : "Awaiting booking")
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingStatus)
                if handoff.status == .awaitingBooking {
                    Button("I confirmed this booking") { confirmBooking(handoff) }
                        .accessibilityIdentifier(AccessibilityID.trainingConfirmVenueBookingButton)
                }
                if handoff.calendarHoldID != nil {
                    Text(calendarHoldStatusText(handoff)).font(.footnote)
                } else {
                    Text("A calendar hold does not confirm a venue booking.")
                        .font(.footnote)
                }
            } else {
                Button("Offer booking link") { offerBooking(sourceURL: sourceURL(for: url), bookingURL: url) }
                    .accessibilityIdentifier(AccessibilityID.trainingVenueBookingLink)
            }
        }
    }

    private var currentHandoff: VenueBookingHandoff? {
        guard let identity = currentIdentity else { return nil }
        return venue.bookingHandoffs?.first { $0.identity == identity }
    }

    private var currentIdentity: VenueBookingIdentity? {
        do {
            return try VenueBookingIdentity(
                venueID: venue.id,
                activityID: selectedActivityID,
                membershipID: membership.id
            )
        } catch {
            return nil
        }
    }

    private var selectedActivityID: String {
        activityIDOverride
            ?? savedHandoffs.first?.identity.activityID
            ?? "new-gym-session"
    }

    private var savedHandoffs: [VenueBookingHandoff] {
        venue.bookingHandoffs?.filter { $0.identity.membershipID == membership.id } ?? []
    }

    private var activityOptions: [(id: String, title: String)] {
        newActivityOptions + savedHandoffs.map { handoff in
            (
                id: handoff.identity.activityID,
                title: "Saved booking \(handoff.identity.activityID.suffix(6))"
            )
        }
    }

    private var activityID: Binding<String> {
        Binding(
            get: { selectedActivityID },
            set: { activityIDOverride = $0 }
        )
    }

    private func presentPublicSearch() {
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

    private func saveEvidence() {
        do {
            let source = try requiredHTTPSURL(sourceURLText)
            let booking = try optionalHTTPSURL(bookingURLText)
            let evidence = try VenueMembershipEvidence(
                eligibility: selectedEligibility,
                sourceURL: source,
                excerpt: excerpt,
                bookingURL: booking
            )
            var records = venue.membershipEvidenceByMembershipID ?? [:]
            records[membership.id, default: []].append(evidence)
            venue.membershipEvidenceByMembershipID = records
            venue.eligibilityByMembershipID[membership.id] = venue.membershipEvidenceAssessment(
                for: membership.id
            ).eligibility
            onPersist()
            sourceURLText = ""
            excerpt = ""
            bookingURLText = ""
            selectedEligibility = .uncertain
            statusMessage = "Source saved. Conflicting or incomplete evidence remains uncertain."
        } catch {
            statusMessage = "Use an HTTPS source and excerpt. Booking links must use the same host."
        }
    }

    private func calendarHoldStatusText(_ handoff: VenueBookingHandoff) -> String {
        handoff.status == .confirmedByUser
            ? "Calendar hold saved; booking confirmed by you."
            : "Calendar hold saved; venue booking is still awaiting."
    }

    private func offerBooking(sourceURL: URL, bookingURL: URL) {
        do {
            let activityID: String
            if selectedActivityID.hasPrefix("new-") {
                activityID = "\(selectedActivityID)-\(UUID().uuidString)"
                activityIDOverride = activityID
            } else {
                activityID = selectedActivityID
            }
            let identity = try VenueBookingIdentity(
                venueID: venue.id,
                activityID: activityID,
                membershipID: membership.id
            )
            let handoff = try VenueBookingHandoff(
                identity: identity,
                sourceURL: sourceURL,
                bookingURL: bookingURL
            )
            .offering()
            try venue.saveBookingHandoff(handoff)
            onPersist()
        } catch {
            statusMessage = "The booking link needs a matching HTTPS source."
        }
    }

    private func confirmBooking(_ handoff: VenueBookingHandoff) {
        do {
            try venue.saveBookingHandoff(handoff.confirmingByUser())
            onPersist()
        } catch {
            statusMessage = "Could not update the booking status."
        }
    }

    private func sourceURL(for bookingURL: URL) -> URL {
        savedEvidence.first(where: { $0.bookingURL == bookingURL })?.sourceURL ?? bookingURL
    }

    private func eligibilityLabel(_ value: VenueMembershipEligibility) -> String {
        switch value {
        case .eligible: "User-verified eligible"
        case .ineligible: "User-verified not eligible"
        case .uncertain: "Uncertain"
        }
    }

    private func requiredHTTPSURL(_ value: String) throws -> URL {
        guard let url = URL(string: value), url.scheme?.lowercased() == "https", url.host != nil else {
            throw DomainValidationError.invalidMembershipEvidence
        }
        return url
    }

    private func optionalHTTPSURL(_ value: String) throws -> URL? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return try requiredHTTPSURL(cleaned)
    }
}

private struct PublicSearchBrowser: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
