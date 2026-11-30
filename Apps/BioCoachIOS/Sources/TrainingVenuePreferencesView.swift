import BioCoachDomain
import SwiftUI

/// Local editor for memberships, venue access, exploration, and equipment preferences.
struct TrainingVenuePreferencesView: View {
    @ObservedObject var store: TrainingSessionStore
    @Environment(\.dismiss) private var dismiss
    @State var preferences: TrainingVenuePreferences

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
}
