import SpindleDomain
import SwiftUI

struct FitNotesGymProfilesSheet: View {
    @ObservedObject var store: TrainingSessionStore
    let askCoach: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var editedGym: TrainingVenueProfile?
    @State private var editedMachine: FitNotesMachineEdit?
    @State private var removal: GuardedUndo<TrainingVenuePreferences>?
    @State private var notice: String?

    private var preferences: TrainingVenuePreferences {
        store.state.venuePreferences
    }

    var body: some View {
        NavigationStack {
            SpindleList {
                removalNotice
                ForEach(preferences.venues) { gym in
                    FitNotesGymSection(
                        gym: gym,
                        isCurrent: preferences.defaultVenueID == gym.id,
                        editMachine: { editedMachine = $0 },
                        perform: { action in perform(action, on: gym) }
                    )
                }
                FitNotesGymCostSection(store: store)
                Button("Add gym", systemImage: "plus") {
                    editedGym = TrainingVenueProfile(id: UUID().uuidString, name: "")
                }
            }
            .navigationTitle("Gym profiles")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $editedGym) { gym in
                FitNotesGymEditor(gym: gym) { await saveGym($0) }
            }
            .sheet(item: $editedMachine) { edit in
                FitNotesMachineEditor(edit: edit) { await saveMachine($0, venueID: edit.gym.id) }
            }
        }
    }

    @ViewBuilder
    private var removalNotice: some View {
        if let notice {
            Text(notice).foregroundStyle(SpindlePalette.inkMuted)
        }
        if let removal {
            Button("Undo", systemImage: "arrow.uturn.backward") {
                Task { await undo(removal) }
            }
            .accessibilityIdentifier("gym.undoRemoval")
        }
    }

    private func perform(_ action: FitNotesGymAction, on gym: TrainingVenueProfile) {
        switch action {
        case .askCoach:
            askCoach("Add the machine in my photo to \(gym.name) and save its exercise.")
            dismiss()
        case .edit:
            editedGym = gym
        case .makeCurrent:
            var next = preferences
            next.defaultVenueID = gym.id
            Task { await persist(next) }
        case .remove:
            var next = preferences
            if next.removeVenue(id: gym.id) {
                Task { await persistRemoval(next, of: gym.name) }
            }
        case let .removeMachine(machine):
            var next = preferences
            if next.removeMachine(id: machine.id, venueID: gym.id) {
                Task { await persistRemoval(next, of: machine.name) }
            }
        }
    }

    private func saveGym(_ gym: TrainingVenueProfile) async {
        var next = preferences
        next.upsertVenue(gym)
        next.defaultVenueID = next.defaultVenueID ?? gym.id
        if await persist(next) {
            editedGym = nil
        }
    }

    private func saveMachine(_ machine: GymMachineProfile, venueID: String) async {
        var next = preferences
        if next.upsertMachine(machine, venueID: venueID), await persist(next) {
            editedMachine = nil
        }
    }

    private func persistRemoval(_ next: TrainingVenuePreferences, of name: String) async {
        let previous = preferences
        if await persist(next) {
            removal = GuardedUndo(expected: next, previous: previous)
            notice = "\(name) removed."
        }
    }

    /// Coach can change gyms while this sheet is open, so undo first checks that nothing else changed.
    private func undo(_ removal: GuardedUndo<TrainingVenuePreferences>) async {
        guard removal.applies(to: preferences), let previous = removal.previous else {
            self.removal = nil
            notice = "Your gyms changed after this removal, so it can’t be undone."
            return
        }
        await persist(previous)
    }

    /// A successful save ends the undo window. A failed one keeps it, so the user can try again.
    @discardableResult
    private func persist(_ next: TrainingVenuePreferences) async -> Bool {
        let saved = await store.coordinator.updateVenuePreferences(next)
        if saved {
            removal = nil
        }
        notice = saved ? nil : "Could not save your gyms. Try again."
        return saved
    }
}
