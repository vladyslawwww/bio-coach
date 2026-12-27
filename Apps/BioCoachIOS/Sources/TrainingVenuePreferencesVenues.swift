import BioCoachDomain
import SwiftUI

extension TrainingVenuePreferencesView {
    var venueSection: some View {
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
                    addMachineButton(for: $venue)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier(AccessibilityID.trainingVenueEditor)
            }
            .onDelete { preferences.venues.remove(atOffsets: $0) }
            addVenueButton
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
            Text("Unknown access stays explicit. Confirm coverage for a visit before it affects ROI.")
        }
    }

    private func addMachineButton(for venue: Binding<TrainingVenueProfile>) -> some View {
        Button("Add machine") {
            var machines = venue.wrappedValue.machines ?? []
            machines.append(GymMachineProfile(
                id: UUID().uuidString,
                name: "",
                exerciseName: "\(venue.wrappedValue.equipmentCategory?.title ?? "Gym") exercise",
                movementGroup: .push
            ))
            venue.wrappedValue.machines = machines
        }
        .accessibilityIdentifier(AccessibilityID.trainingMachineAddButton)
    }

    private var addVenueButton: some View {
        Button("Add venue") {
            let venue = TrainingVenueProfile(id: UUID().uuidString, name: "")
            preferences.venues.append(venue)
            if preferences.defaultVenueID == nil {
                preferences.defaultVenueID = venue.id
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingVenueAddButton)
    }

    func persistVenuePreferences() {
        let snapshot = preferences
        Task {
            if await !store.updateVenuePreferences(snapshot) {
                saveError = "Your latest venue change could not be saved yet. Tap Save preferences to retry."
            }
        }
    }

    func equipmentBinding(_ venue: Binding<TrainingVenueProfile>) -> Binding<String> {
        Binding(
            get: { venue.wrappedValue.equipment.joined(separator: ", ") },
            set: { venue.wrappedValue.equipment = $0.split(separator: ",").map(String.init) }
        )
    }

    func eligibilityBinding(
        _ venue: Binding<TrainingVenueProfile>,
        membershipID: String
    ) -> Binding<VenueMembershipEligibility> {
        Binding(
            get: { venue.wrappedValue.eligibilityByMembershipID[membershipID] ?? .uncertain },
            set: { venue.wrappedValue.eligibilityByMembershipID[membershipID] = $0 }
        )
    }

    func equipmentCategoryBinding(_ venue: Binding<TrainingVenueProfile>) -> Binding<TrainingEquipment?> {
        Binding(
            get: { venue.wrappedValue.equipmentCategory },
            set: { venue.wrappedValue.equipmentCategory = $0 }
        )
    }

    func machineBinding(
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
