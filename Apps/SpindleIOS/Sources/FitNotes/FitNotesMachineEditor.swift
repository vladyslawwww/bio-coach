import SpindleDomain
import SpindleVision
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

/// Adds or edits one machine by hand, without a Clew key or connection.
struct FitNotesMachineEditor: View {
    private struct OtherExercise: Identifiable {
        let id = UUID()
        var name: String
    }

    private struct SettingRow: Identifiable {
        let id = UUID()
        var name: String
        var value: String
    }

    @Environment(\.dismiss) private var dismiss
    @State private var draft: GymMachineProfile
    private let original: GymMachineProfile
    @State private var others: [OtherExercise]
    @State private var settings: [SettingRow]
    @State private var saving = false
    let gymName: String
    let isNew: Bool
    let save: (GymMachineProfile) async -> Void

    init(edit: FitNotesMachineEdit, save: @escaping (GymMachineProfile) async -> Void) {
        _draft = State(initialValue: edit.machine)
        original = edit.machine
        _others = State(initialValue: (edit.machine.otherExerciseNames ?? []).map { OtherExercise(name: $0) })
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
                    LabelScanButton(title: "Scan the placard", onScan: fill)
                    TextField("Machine name", text: $draft.name)
                        .accessibilityLabel("Machine name")
                        .accessibilityIdentifier("gym.machine.name")
                    TextField("Main exercise", text: $draft.exerciseName)
                        .accessibilityLabel("Main exercise")
                        .accessibilityIdentifier("gym.machine.exercise")
                    Picker("Movement", selection: $draft.movementGroup) {
                        ForEach(TrainingCoverageGroup.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("Load step (kg, optional)", value: $draft.loadIncrementKg, format: .number)
                        .keyboardType(.decimalPad)
                }
                Section("Also used for") {
                    if let kind, !missing(from: kind).isEmpty {
                        Button("Add usual \(kind.name) exercises", systemImage: "sparkles") { add(kind) }
                            .accessibilityIdentifier("gym.machine.usual")
                    }
                    ForEach($others) { $exercise in
                        TextField("Exercise", text: $exercise.name)
                    }
                    .onDelete { others.remove(atOffsets: $0) }
                    Button("Add exercise", systemImage: "plus") { others.append(OtherExercise(name: "")) }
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

    private var kind: GymMachineKind? {
        GymMachineKind.named(in: [draft.name])
    }

    private func missing(from kind: GymMachineKind) -> [String] {
        let listed = Set(([draft.exerciseName] + others.map(\.name)).map(TrainingExerciseIdentity.id(for:)))
        return kind.exerciseNames.filter { !listed.contains(TrainingExerciseIdentity.id(for: $0)) }
    }

    private func add(_ kind: GymMachineKind) {
        var names = missing(from: kind)
        if draft.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !names.isEmpty {
            draft.exerciseName = names.removeFirst()
            draft.movementGroup = kind.movement
        }
        others += names.map { OtherExercise(name: $0) }
    }

    private func fill(from scan: LabelScan) -> String {
        let lines = scan.rows.map(\.text)
        guard let kind = GymMachineKind.named(in: lines) else {
            return "No known machine name found. Photograph the name on the machine, or type it in."
        }
        if isNew {
            // A second photo replaces what the first one filled in.
            draft.exerciseName = ""
            others = []
        }
        if isNew || draft.name.isEmpty {
            draft.name = [GymMachineKind.maker(in: lines), kind.name].compactMap(\.self)
                .joined(separator: " ")
        }
        add(kind)
        return "Found \(kind.name). Remove any exercises you don't do on it."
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
            otherExerciseNames: others.map(\.name),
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
