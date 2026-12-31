import SpindleDomain
import SwiftUI

/// Simple routine builder and editor: name, ordered exercises, default sets/reps.
struct FitNotesRoutineEditorSheet: View {
    let existing: WorkoutRoutine?
    let onSave: (WorkoutRoutine) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var exercises: [WorkoutRoutineExercise]
    @State private var customName = ""
    @State private var showCatalogPicker = false

    init(existing: WorkoutRoutine?, onSave: @escaping (WorkoutRoutine) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _exercises = State(initialValue: existing?.exercises ?? [])
    }

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section("Routine name") {
                    TextField("e.g. Push day, full body", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section("Exercises (\(exercises.count))") {
                    ForEach($exercises) { $item in
                        FitNotesRoutineTargetEditor(item: $item)
                    }
                    .onDelete { exercises.remove(atOffsets: $0) }
                    .onMove { exercises.move(fromOffsets: $0, toOffset: $1) }
                    Button { showCatalogPicker = true } label: {
                        Label("Add from exercise catalog", systemImage: "plus.circle.fill")
                    }
                    HStack {
                        TextField("Or add custom exercise", text: $customName)
                            .textInputAutocapitalization(.words)
                        Button("Add") {
                            let trimmed = customName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            exercises.append(WorkoutRoutineExercise(exerciseName: trimmed))
                            customName = ""
                        }
                        .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Routine" : "Edit Routine")
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .secondaryAction) {
                    EditButton()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let saved = WorkoutRoutine(
                            id: existing?.id ?? UUID(),
                            name: name,
                            exercises: exercises,
                            notes: existing?.notes,
                            updatedAt: Date()
                        )
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || exercises
                        .isEmpty)
                }
            }
            .sheet(isPresented: $showCatalogPicker) {
                ExercisePickerSheet(
                    currentExerciseName: "",
                    onSelect: { definition in
                        exercises.append(
                            WorkoutRoutineExercise(
                                exerciseName: definition.name,
                                exerciseID: definition.id,
                                muscleGroup: definition.primaryMuscle,
                                defaultSets: 3,
                                defaultReps: definition.minReps
                            )
                        )
                        showCatalogPicker = false
                    },
                    onCancel: { showCatalogPicker = false }
                )
            }
        }
    }
}
