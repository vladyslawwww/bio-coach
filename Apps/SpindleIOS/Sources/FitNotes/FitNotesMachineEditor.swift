import SpindleDomain
import SwiftUI

struct FitNotesMachineEdit: Identifiable {
    let gym: TrainingVenueProfile
    let machine: GymMachineProfile
    let isNew: Bool

    var id: String {
        machine.id
    }
}

extension FitNotesMachineEdit {
    init(newMachineAt gym: TrainingVenueProfile) {
        self.init(
            gym: gym,
            machine: GymMachineProfile(
                id: UUID().uuidString, name: "", exerciseName: "", movementGroup: .push
            ),
            isNew: true
        )
    }
}

/// Adds or edits one machine by hand, without a Coach key or connection.
struct FitNotesMachineEditor: View {
    private struct SettingRow: Identifiable {
        let id = UUID()
        var name: String
        var value: String
    }

    @Environment(\.dismiss) private var dismiss
    @State private var draft: GymMachineProfile
    private let original: GymMachineProfile
    @State private var settings: [SettingRow]
    @State private var saving = false
    let gymName: String
    let isNew: Bool
    let save: (GymMachineProfile) async -> Void

    init(edit: FitNotesMachineEdit, save: @escaping (GymMachineProfile) async -> Void) {
        _draft = State(initialValue: edit.machine)
        original = edit.machine
        _settings = State(initialValue: (edit.machine.settings ?? [:]).sorted { $0.key < $1.key }
            .map { SettingRow(name: $0.key, value: $0.value) })
        gymName = edit.gym.name
        isNew = edit.isNew
        self.save = save
    }

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section(gymName) {
                    TextField("Machine name", text: $draft.name)
                        .accessibilityIdentifier("gym.machine.name")
                    TextField("Exercise", text: $draft.exerciseName)
                        .accessibilityIdentifier("gym.machine.exercise")
                    Picker("Movement", selection: $draft.movementGroup) {
                        ForEach(TrainingCoverageGroup.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("Load step (kg, optional)", value: $draft.loadIncrementKg, format: .number)
                        .keyboardType(.decimalPad)
                }
                Section("Your settings") {
                    ForEach($settings) { $row in
                        HStack {
                            TextField("Seat height", text: $row.name)
                            TextField("Position", text: $row.value)
                        }
                    }
                    .onDelete { settings.remove(atOffsets: $0) }
                    Button("Add setting", systemImage: "plus") {
                        settings.append(SettingRow(name: "", value: ""))
                    }
                }
            }
            .navigationTitle(isNew ? "Add Machine" : "Edit Machine")
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await persist() } }
                        .disabled(saving || !isValid)
                        .accessibilityIdentifier("gym.machine.save")
                }
            }
        }
    }

    private var isValid: Bool {
        [draft.name, draft.exerciseName].allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } && draft.loadIncrementKg.map { $0.isFinite && $0 > 0 } != false
    }

    private func persist() async {
        saving = true
        defer { saving = false }
        let pairs = settings.compactMap { row -> (String, String)? in
            let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = row.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty || value.isEmpty ? nil : (name, value)
        }
        await save(GymMachineProfile(
            id: draft.id,
            name: draft.name,
            description: draft.description,
            exerciseName: draft.exerciseName,
            exerciseID: original.exerciseID(whenNamed: draft.exerciseName),
            movementGroup: draft.movementGroup,
            photoData: draft.photoData,
            settings: pairs.isEmpty ? nil : Dictionary(pairs) { _, latest in latest },
            loadIncrementKg: draft.loadIncrementKg,
            cableRatio: draft.cableRatio
        ))
    }
}

private extension TrainingCoverageGroup {
    var title: String {
        switch self {
        case .lowerBody: "Lower body"
        case .hipHinge: "Hip hinge"
        case .push: "Push"
        case .pull: "Pull"
        case .trunk: "Trunk"
        }
    }
}
