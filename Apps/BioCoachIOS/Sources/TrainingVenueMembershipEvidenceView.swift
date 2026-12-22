import BioCoachCoach
import BioCoachDomain
import SwiftUI

struct VenueMembershipEvidenceEditor: View {
    @Binding var venue: TrainingVenueProfile
    let membership: GymMembershipProfile
    let onPersist: () -> Void
    @State var sourceURLText = ""
    @State var excerpt = ""
    @State var bookingURLText = ""
    @State var selectedEligibility = VenueMembershipEligibility.uncertain
    @State var searchURL: URL?
    @State var isSearchPresented = false
    @State var statusMessage: String?
    @State var activityIDOverride: String?
    @State var isReadingDirectory = false

    let newActivityOptions = [
        (id: "new-gym-session", title: "New gym session"),
        (id: "new-fitness-class", title: "New fitness class"),
        (id: "new-pool-session", title: "New pool session"),
        (id: "new-other-activity", title: "New other activity"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(membership.name.isEmpty ? "Unnamed membership" : membership.name)
                .font(.subheadline.weight(.semibold))
            TextField("Official public directory URL", text: $sourceURLText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(AccessibilityID.trainingVenuePublicSourceURL)
            Button(isReadingDirectory ? "Reading official directory…" : "Read official directory") {
                readOfficialDirectory()
            }
            .disabled(isReadingDirectory || venue.name.isEmpty || membership.name.isEmpty)
            .accessibilityIdentifier(AccessibilityID.trainingReadOfficialDirectoryButton)
            Button("Search public web") { presentPublicSearch() }
                .disabled(venue.name.isEmpty || membership.name.isEmpty)
                .accessibilityIdentifier(AccessibilityID.trainingVerifyMembershipsButton)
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
        .onAppear {
            if sourceURLText.isEmpty {
                sourceURLText = venue.membershipDirectoryURLByMembershipID?[membership.id] ?? ""
            }
        }
        .padding(.vertical, 6)
    }
}
