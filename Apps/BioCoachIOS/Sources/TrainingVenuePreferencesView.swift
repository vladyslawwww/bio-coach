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
                    VenueMembershipLookupPanel(
                        venue: $venue,
                        memberships: preferences.memberships,
                        onPersist: persistVenuePreferences
                    )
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

    private func persistVenuePreferences() {
        let snapshot = preferences
        Task { await store.updateVenuePreferences(snapshot) }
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
