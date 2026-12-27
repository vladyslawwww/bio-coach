import BioCoachDomain
import SwiftUI

/// Local editor for memberships, venue access, exploration, and equipment preferences.
struct TrainingVenuePreferencesView: View {
    @ObservedObject var store: TrainingSessionStore
    @Environment(\.dismiss) private var dismiss
    @State var preferences: TrainingVenuePreferences
    @State var saveError: String?
    @State var isSavingPreferences = false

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
                    Task { await saveAndDismiss() }
                }
                .disabled(isSavingPreferences || store.state.isSaving)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.trainingVenuePreferencesSaveButton)
                if let saveError {
                    Text(saveError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Memberships & venues")
        .navigationBarTitleDisplayMode(.inline)
    }

    @MainActor
    private func saveAndDismiss() async {
        guard !isSavingPreferences else { return }
        isSavingPreferences = true
        defer { isSavingPreferences = false }
        guard await store.updateVenuePreferences(preferences) else {
            saveError = "Your preferences could not be saved yet. Try again."
            return
        }
        saveError = nil
        dismiss()
    }
}
