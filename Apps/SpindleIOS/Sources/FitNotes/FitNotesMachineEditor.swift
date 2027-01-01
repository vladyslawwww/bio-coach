import SpindleDomain
import SwiftUI

/// Adds or edits one machine by hand, without a Clew key or connection.
struct FitNotesMachineEditor: View {
    struct OtherExercise: Identifiable {
        let id = UUID()
        var name: String
    }

    struct ScannedMachine {
        let name: String
        let kind: GymMachineKind
    }

    private struct SettingRow: Identifiable {
        let id = UUID()
        var name: String
        var value: String
    }

    @Environment(\.dismiss) private var dismiss
    @State var draft: GymMachineProfile
    private let original: GymMachineProfile
    @State var others: [OtherExercise]
    @State private var settings: [SettingRow]
    @State private var saving = false
    /// The form as the last scan left it, or an untouched new one. Anything else is the user's own.
    @State var replaceable: [String]
    @State var pending: ScannedMachine?
    let gymName: String
    let isNew: Bool
    let save: (GymMachineProfile) async -> Void

    init(edit: FitNotesMachineEdit, save: @escaping (GymMachineProfile) async -> Void) {
        _draft = State(initialValue: edit.machine)
        original = edit.machine
        _others = State(initialValue: (edit.machine.otherExerciseNames ?? []).map { OtherExercise(name: $0) })
        _settings = State(initialValue: (edit.machine.settings ?? [:]).sorted { $0.key < $1.key }
            .map { SettingRow(name: $0.key, value: $0.value) })
        _replaceable = State(initialValue: edit.isNew ? ["", "", edit.machine.movementGroup.rawValue] : [])
        gymName = edit.gym.name
        isNew = edit.isNew
        self.save = save
    }

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section(gymName) {
                    LabelScanButton(title: "Scan the placard", onScan: read)
                        .confirmationDialog(
                            "Replace this machine's details?",
                            isPresented: Binding(get: { pending != nil }, set: { _ in pending = nil }),
                            titleVisibility: .visible,
                            presenting: pending
                        ) { scanned in
                            Button("Use \(scanned.name)") { fill(from: scanned) }
                            Button("Keep what's here", role: .cancel) {}
                        } message: { scanned in
                            Text("The name and exercises become those of a \(scanned.kind.name).")
                        }
                    TextField("Machine name", text: $draft.name)
                        .accessibilityLabel("Machine name")
                        .accessibilityIdentifier(AccessibilityID.machineName)
                    TextField("Main exercise", text: $draft.exerciseName)
                        .accessibilityLabel("Main exercise")
                        .accessibilityIdentifier("gym.machine.exercise")
                    if let kind, kind.isOneOfSeveral, hasNoMainExercise {
                        ForEach(kind.exerciseNames, id: \.self) { name in
                            Button("Use \(name)") { use(name, movement: kind.movement) }
                        }
                    }
                    Picker("Movement", selection: $draft.movementGroup) {
                        ForEach(TrainingCoverageGroup.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("Load step (kg, optional)", value: $draft.loadIncrementKg, format: .number)
                        .keyboardType(.decimalPad)
                }
                Section("Also used for") {
                    if let kind, !kind.isOneOfSeveral, !missing(from: kind).isEmpty {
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
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.machineCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await persist() } }
                        .disabled(saving || !isValid)
                        .accessibilityIdentifier(AccessibilityID.machineSave)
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
            otherExerciseNames: others.map(\.name),
            movementGroup: draft.movementGroup,
            photoData: draft.photoData,
            settings: pairs.isEmpty ? nil : Dictionary(pairs) { _, latest in latest },
            loadIncrementKg: draft.loadIncrementKg,
            cableRatio: draft.cableRatio
        ))
    }
}
