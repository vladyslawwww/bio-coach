import BioCoachDomain
import SwiftUI

extension TrainingVenuePreferencesView {
    var membershipSection: some View {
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

    var preferenceSection: some View {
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
}
