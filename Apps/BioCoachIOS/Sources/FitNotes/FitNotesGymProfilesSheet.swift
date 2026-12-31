import BioCoachDomain
import SwiftUI

struct FitNotesGymProfilesSheet: View {
    @ObservedObject var store: TrainingSessionStore
    let askCoach: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var editedGym: TrainingVenueProfile?
    @State private var notice: String?

    private var preferences: TrainingVenuePreferences {
        store.state.venuePreferences
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(preferences.venues) { gym in
                    Section(gym.name) {
                        gymInventory(gym)
                        Button("Edit Gym") { editedGym = gym }
                        Button("Add Machines with Coach", systemImage: "camera") {
                            askCoach("Add the machine in my photo to \(gym.name) and save its exercise.")
                            dismiss()
                        }
                    }
                }
                if let notice {
                    Text(notice).foregroundStyle(.secondary)
                }
                Button("Add Gym", systemImage: "plus") {
                    editedGym = TrainingVenueProfile(id: UUID().uuidString, name: "")
                }
            }
            .navigationTitle("Gym Profiles")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $editedGym) { gym in
                FitNotesGymEditor(gym: gym) { revised in
                    var next = preferences
                    next.venues.removeAll { $0.id == revised.id }
                    next.venues.append(revised)
                    if next.defaultVenueID == nil {
                        next.defaultVenueID = revised.id
                    }
                    if await store.coordinator.updateVenuePreferences(next) {
                        editedGym = nil
                    } else {
                        notice = "Could not save this gym."
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func gymInventory(_ gym: TrainingVenueProfile) -> some View {
        if !gym.equipment.isEmpty {
            Text(gym.equipment.joined(separator: ", ")).foregroundStyle(.secondary)
        }
        ForEach(gym.machines ?? []) { machine in
            VStack(alignment: .leading) {
                Text(machine.name)
                Text(machine.exerciseName).font(.caption).foregroundStyle(.secondary)
                if let settings = machine.settings, !settings.isEmpty {
                    Text(settings.keys.sorted().map { "\($0) \(settings[$0, default: ""])" }
                        .joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if preferences.defaultVenueID != gym.id {
            Button("Use This Gym") { Task { await makeDefault(gym.id) } }
        } else {
            Label("Current Gym", systemImage: "checkmark.circle")
        }
    }

    private func makeDefault(_ id: String) async {
        var next = preferences
        next.defaultVenueID = id
        notice = await store.coordinator.updateVenuePreferences(next) ? nil : "Could not select this gym."
    }
}
