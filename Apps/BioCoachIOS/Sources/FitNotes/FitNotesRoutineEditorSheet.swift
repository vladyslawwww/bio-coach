import BioCoachDomain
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
            Form {
                Section("Routine name") {
                    TextField("e.g. Push Day, Full Body", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section("Exercises (\(exercises.count))") {
                    ForEach(exercises) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.exerciseName).font(.subheadline.weight(.semibold))
                                let summary = "\(item.defaultSets) sets × \(item.defaultReps) reps"
                                Text("\(summary) · \(item.restSeconds)s rest")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .onDelete { offsets in
                        exercises.remove(atOffsets: offsets)
                    }
                    Button { showCatalogPicker = true } label: {
                        Label("Add from Exercise Catalog", systemImage: "plus.circle.fill")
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
            .toolbar {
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
