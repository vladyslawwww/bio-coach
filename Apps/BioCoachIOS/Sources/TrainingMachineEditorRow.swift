import BioCoachDomain
import PhotosUI
import SwiftUI

/// Editable name, exercise, movement fit, description, and optional local image for one machine.
struct TrainingMachineEditorRow: View {
    @Binding var machine: GymMachineProfile
    @State private var photo: PhotosPickerItem?
    @State private var photoMessage: String?

    var body: some View {
        let hasPhoto = machine.photoData != nil
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Machine name", text: $machine.name)
            TextField("Description", text: $machine.description, axis: .vertical)
            TextField("Exercise", text: $machine.exerciseName)
            Picker("Movement group", selection: $machine.movementGroup) {
                ForEach(TrainingCoverageGroup.allCases, id: \.self) { group in
                    Text(String(describing: group)).tag(group)
                }
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label(
                    hasPhoto ? "Replace machine photo" : "Add machine photo",
                    systemImage: "photo"
                )
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            if machine.photoData != nil {
                Label("Photo saved on this device", systemImage: "photo")
                    .font(.caption)
                Button("Remove photo", role: .destructive) {
                    machine.photoData = nil
                }
            }
            if let photoMessage {
                Text(photoMessage).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingMachineEditor)
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoMessage = "This photo could not be loaded."
                return
            }
            machine.photoData = data
            photoMessage = nil
        } catch {
            photoMessage = "The machine photo could not be saved."
        }
    }
}
