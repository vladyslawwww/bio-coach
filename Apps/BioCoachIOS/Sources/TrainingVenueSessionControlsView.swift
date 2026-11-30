import BioCoachDomain
import SwiftUI

/// Venue choice and explicit membership coverage confirmation for an active session.
struct TrainingVenueSessionControlsView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        if !store.state.venuePreferences.venues.isEmpty {
            Picker("Venue", selection: Binding(
                get: { store.state.draft.venueID },
                set: { store.updateDraftVenue($0) }
            )) {
                Text("Home / no venue").tag(nil as String?)
                ForEach(store.state.venuePreferences.venues) { venue in
                    Text(venue.name).tag(Optional(venue.id))
                }
            }
            .disabled(store.state.isSaving)
            .accessibilityIdentifier(AccessibilityID.trainingVenuePicker)
            if let venue = store.state.venuePreferences.venues.first(where: {
                $0.id == store.state.draft.venueID
            }) {
                equipment(for: venue)
                membershipConfirmations(for: venue)
            }
        }
    }

    @ViewBuilder
    private func equipment(for venue: TrainingVenueProfile) -> some View {
        if store.state.venuePreferences.adaptsToVenueEquipment, !venue.equipment.isEmpty {
            LabeledContent("Available equipment", value: venue.equipment.joined(separator: ", "))
                .font(.caption)
                .accessibilityIdentifier(AccessibilityID.trainingVenueEquipmentSummary)
        }
    }

    private func membershipConfirmations(for venue: TrainingVenueProfile) -> some View {
        ForEach(store.state.venuePreferences.memberships) { membership in
            let eligibility = venue.eligibilityByMembershipID[membership.id] ?? .uncertain
            if eligibility == .ineligible {
                Text("\(membership.name): not eligible at this venue")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Confirm \(membership.name) covers this visit", isOn: Binding(
                    get: { store.state.draft.confirmedEligibleMembershipIDs.contains(membership.id) },
                    set: { store.setDraftMembershipEligibility(membership.id, confirmed: $0) }
                ))
                .accessibilityIdentifier(AccessibilityID.trainingMembershipVisitConfirmation)
                if eligibility == .uncertain {
                    Text("Eligibility is uncertain. Confirm coverage before this visit affects ROI.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
