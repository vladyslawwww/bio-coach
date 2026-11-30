import BioCoachCoach
import BioCoachDomain
import SwiftUI

/// Local editor for memberships, venue access, exploration, and equipment preferences.
struct TrainingVenuePreferencesView: View {
    @ObservedObject var store: TrainingSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var preferences: TrainingVenuePreferences

    init(store: TrainingSessionStore) {
        self.store = store
        _preferences = State(initialValue: store.state.venuePreferences)
    }

    var body: some View {
        Form {
            membershipSection
            venueSection
            preferenceSection
            Section {
                Button("Save preferences") {
                    Task {
                        await store.updateVenuePreferences(preferences)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.trainingVenuePreferencesSaveButton)
            }
        }
        .navigationTitle("Memberships & venues")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var membershipSection: some View {
        Section {
            ForEach($preferences.memberships) { $membership in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Membership name", text: $membership.name)
                    TextField("Monthly cost", value: $membership.monthlyFee, format: .number)
                        .keyboardType(.decimalPad)
                    TextField("Currency code", text: $membership.currencyCode)
                        .textInputAutocapitalization(.characters)
                }
                .accessibilityIdentifier(AccessibilityID.trainingMembershipEditor)
            }
            .onDelete { preferences.memberships.remove(atOffsets: $0) }
            Button("Add membership") {
                let membership = GymMembershipProfile(
                    id: UUID().uuidString,
                    name: "",
                    monthlyFee: 0,
                    currencyCode: Locale.current.currency?.identifier ?? "USD"
                )
                preferences.memberships.append(membership)
                if preferences.defaultMembershipID == nil {
                    preferences.defaultMembershipID = membership.id
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingMembershipAddButton)
            if !preferences.memberships.isEmpty {
                Picker("Membership for ROI", selection: $preferences.defaultMembershipID) {
                    ForEach(preferences.memberships) { membership in
                        Text(membership.name.isEmpty ? "Unnamed membership" : membership.name)
                            .tag(Optional(membership.id))
                    }
                }
                .accessibilityIdentifier(AccessibilityID.trainingDefaultMembershipPicker)
            }
        } header: {
            Text("Memberships")
        } footer: {
            Text("A visit counts only for memberships you confirm at the end of that session.")
        }
    }

    private var venueSection: some View {
        Section {
            ForEach($preferences.venues) { $venue in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Venue name", text: $venue.name)
                    TextField("Equipment, separated by commas", text: equipmentBinding($venue))
                    Picker("Exercise equipment", selection: equipmentCategoryBinding($venue)) {
                        Text("Unspecified").tag(nil as TrainingEquipment?)
                        ForEach(TrainingEquipment.allCases) { category in
                            Text(category.title).tag(Optional(category))
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingVenueEquipmentCategoryPicker)
                    ForEach(preferences.memberships) { membership in
                        Picker(
                            "\(membership.name.isEmpty ? "Membership" : membership.name) access",
                            selection: eligibilityBinding($venue, membershipID: membership.id)
                        ) {
                            Text("Unknown").tag(VenueMembershipEligibility.uncertain)
                            Text("Eligible").tag(VenueMembershipEligibility.eligible)
                            Text("Not eligible").tag(VenueMembershipEligibility.ineligible)
                        }
                    }
                    VenueMembershipLookupPanel(venue: $venue, memberships: preferences.memberships)
                    ForEach(venue.machines ?? []) { machine in
                        TrainingMachineEditorRow(machine: machineBinding($venue, id: machine.id))
                    }
                    Button("Add machine") {
                        var machines = venue.machines ?? []
                        machines.append(GymMachineProfile(
                            id: UUID().uuidString,
                            name: "",
                            exerciseName: "\(venue.equipmentCategory?.title ?? "Gym") exercise",
                            movementGroup: .push
                        ))
                        venue.machines = machines
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingMachineAddButton)
                }
                .accessibilityIdentifier(AccessibilityID.trainingVenueEditor)
            }
            .onDelete { preferences.venues.remove(atOffsets: $0) }
            Button("Add venue") {
                let venue = TrainingVenueProfile(id: UUID().uuidString, name: "")
                preferences.venues.append(venue)
                if preferences.defaultVenueID == nil {
                    preferences.defaultVenueID = venue.id
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingVenueAddButton)
            if !preferences.venues.isEmpty {
                Picker("Usual venue", selection: $preferences.defaultVenueID) {
                    ForEach(preferences.venues) { venue in
                        Text(venue.name.isEmpty ? "Unnamed venue" : venue.name)
                            .tag(Optional(venue.id))
                    }
                }
                .accessibilityIdentifier(AccessibilityID.trainingDefaultVenuePicker)
            }
        } header: {
            Text("Training venues")
        } footer: {
            Text(
                "Unknown access stays explicit. Confirm coverage for a visit before it affects ROI."
            )
        }
    }

    private var preferenceSection: some View {
        Section("Exploration & equipment") {
            Toggle("Suggest optional venue trials", isOn: $preferences.suggestsTrials)
                .accessibilityIdentifier(AccessibilityID.trainingTrialSuggestionsToggle)
            Stepper(value: $preferences.explorationFrequencySessions, in: 0 ... 30) {
                LabeledContent(
                    "Suggest every",
                    value: preferences.explorationFrequencySessions == 0
                        ? "Off"
                        : "\(preferences.explorationFrequencySessions) sessions"
                )
            }
            .disabled(!preferences.suggestsTrials)
            .accessibilityIdentifier(AccessibilityID.trainingExplorationFrequencyStepper)
            Toggle("Adapt suggestions to venue equipment", isOn: $preferences.adaptsToVenueEquipment)
                .accessibilityIdentifier(AccessibilityID.trainingEquipmentAdaptationToggle)
        }
    }

    private func equipmentBinding(_ venue: Binding<TrainingVenueProfile>) -> Binding<String> {
        Binding(
            get: { venue.wrappedValue.equipment.joined(separator: ", ") },
            set: { venue.wrappedValue.equipment = $0.split(separator: ",").map(String.init) }
        )
    }

    private func eligibilityBinding(
        _ venue: Binding<TrainingVenueProfile>,
        membershipID: String
    ) -> Binding<VenueMembershipEligibility> {
        Binding(
            get: { venue.wrappedValue.eligibilityByMembershipID[membershipID] ?? .uncertain },
            set: { venue.wrappedValue.eligibilityByMembershipID[membershipID] = $0 }
        )
    }

    private func equipmentCategoryBinding(_ venue: Binding<TrainingVenueProfile>)
        -> Binding<TrainingEquipment?>
    {
        Binding(
            get: { venue.wrappedValue.equipmentCategory },
            set: { venue.wrappedValue.equipmentCategory = $0 }
        )
    }

    private func machineBinding(
        _ venue: Binding<TrainingVenueProfile>,
        id: String
    ) -> Binding<GymMachineProfile> {
        Binding(
            get: {
                venue.wrappedValue.machines?.first(where: { $0.id == id })
                    ?? GymMachineProfile(id: id, name: "", exerciseName: "", movementGroup: .push)
            },
            set: { value in
                var machines = venue.wrappedValue.machines ?? []
                if let index = machines.firstIndex(where: { $0.id == id }) {
                    machines[index] = value
                    venue.wrappedValue.machines = machines
                }
            }
        )
    }
}

private struct VenueMembershipLookupPanel: View {
    @Binding var venue: TrainingVenueProfile
    let memberships: [GymMembershipProfile]
    @State private var results: [MembershipEligibilityResult] = []
    @State private var bookingHandoffs: [String: VenueBookingHandoff] = [:]
    @State private var isLookingUp = false
    @State private var statusMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Public evidence endpoint (HTTPS)", text: endpointBinding)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(AccessibilityID.trainingVenuePublicLookupEndpoint)
            Button(isLookingUp ? "Checking…" : "Check configured memberships") {
                Task { await lookupMemberships() }
            }
            .disabled(isLookingUp || memberships.count < 2)
            .accessibilityIdentifier(AccessibilityID.trainingVerifyMembershipsButton)
            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(results.indices, id: \.self) { index in
                evidenceResult(at: index)
            }
        }
        .padding(.vertical, 6)
    }

    private var endpointBinding: Binding<String> {
        Binding(
            get: { venue.publicMembershipLookupEndpoint ?? "" },
            set: { venue.publicMembershipLookupEndpoint = $0 }
        )
    }

    @ViewBuilder
    private func evidenceResult(at index: Int) -> some View {
        let result = results[index]
        let membership = memberships[index]
        VStack(alignment: .leading, spacing: 5) {
            Text("\(membership.name): \(eligibilityLabel(result.eligibility))")
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier(AccessibilityID.trainingMembershipEligibilityResult)
            ForEach(result.evidence.indices, id: \.self) { evidenceIndex in
                let evidence = result.evidence[evidenceIndex]
                Link("Source: \(evidence.sourceURL.host ?? "Public source")", destination: evidence.sourceURL)
                    .font(.footnote)
                    .accessibilityIdentifier(AccessibilityID.trainingMembershipEvidenceLink)
                if !evidence.excerpt.isEmpty {
                    Text(evidence.excerpt).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let handoff = bookingHandoffs[membership.id], let bookingURL = handoff.bookingURL {
                HStack {
                    Link("Open verified booking page", destination: bookingURL)
                        .accessibilityIdentifier(AccessibilityID.trainingVenueBookingLink)
                    Text(handoff.status == .confirmedByUser ? "Booking confirmed" : "Awaiting booking")
                        .font(.footnote)
                        .accessibilityIdentifier(AccessibilityID.trainingVenueBookingStatus)
                }
                if handoff.status == .awaitingBooking {
                    Button("I confirmed this booking") {
                        bookingHandoffs[membership.id] = handoff.confirmingByUser()
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingConfirmVenueBookingButton)
                }
                Text("A calendar hold does not confirm a venue booking.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @MainActor
    private func lookupMemberships() async {
        guard
            memberships.count >= 2,
            !venue.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            memberships.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else {
            statusMessage = "Add a venue and at least two named memberships first."
            return
        }
        guard
            let rawEndpoint = venue.publicMembershipLookupEndpoint,
            let endpoint = URL(string: rawEndpoint),
            endpoint.scheme?.lowercased() == "https",
            endpoint.host != nil
        else {
            statusMessage = "Enter a public HTTPS evidence endpoint."
            return
        }
        isLookingUp = true
        defer { isLookingUp = false }
        do {
            let source = try JSONPublicMembershipEvidenceSource(endpoint: endpoint)
            let verifier = MembershipEligibilityVerifier(source: source)
            results = try await verifier.verify(
                venueName: venue.name,
                memberships: memberships.map(\.name)
            )
            for (index, result) in results.enumerated() where index < memberships.count {
                let membership = memberships[index]
                venue.eligibilityByMembershipID[membership.id] = result.eligibility
                let handoff = VenueBookingHandoff(bookingURL: result.trustedBookingURL).offering()
                bookingHandoffs[membership.id] = handoff
            }
            statusMessage = "Public evidence checked. Missing or conflicting claims stay uncertain."
        } catch {
            markLookupUnavailable()
        }
    }

    private func markLookupUnavailable() {
        results = memberships.map { membership in
            MembershipEligibilityResult(
                request: PublicVenueLookupRequest(venueName: venue.name, membershipName: membership.name),
                evidence: []
            )
        }
        for membership in memberships {
            venue.eligibilityByMembershipID[membership.id] = .uncertain
            bookingHandoffs[membership.id] = VenueBookingHandoff(bookingURL: nil)
        }
        statusMessage = "Lookup unavailable. Eligibility remains uncertain."
    }

    private func eligibilityLabel(_ eligibility: VenueMembershipEligibility) -> String {
        switch eligibility {
        case .eligible: "Verified eligible"
        case .ineligible: "Verified not eligible"
        case .uncertain: "Uncertain"
        }
    }
}
