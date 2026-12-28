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
                .disabled(isSavingPreferences)
            venueSection
                .disabled(isSavingPreferences)
            preferenceSection
                .disabled(isSavingPreferences)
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
        let snapshot = preferences
        guard await store.updateVenuePreferences(snapshot) else {
            saveError = "Your preferences could not be saved yet. Try again."
            return
        }
        guard preferences == snapshot else {
            saveError = "Your draft changed while saving. Tap Save preferences to save your latest edits."
            return
        }
        saveError = nil
        dismiss()
    }
}
