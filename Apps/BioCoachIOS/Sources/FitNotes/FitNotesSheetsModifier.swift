import BioCoachDomain
import SwiftUI

/// Presents FitNotes exercise picker, routines sheet, active exercise logger, and save-as-routine alert.
struct FitNotesSheetsModifier: ViewModifier {
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    @ObservedObject var trainingStore: TrainingSessionStore
    @Binding var showAddExercise: Bool
    @Binding var showRoutines: Bool
    @Binding var showSaveRoutineAlert: Bool
    @Binding var routineNameDraft: String
    @Binding var activeExercise: FitNotesExerciseSelection?
    let onWorkoutSaved: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showAddExercise) {
                FitNotesAddExerciseSheet(history: trainingStore.state.history, onSelect: handleSelection)
            }
            .sheet(isPresented: $showRoutines) {
                FitNotesRoutinesSheet(fitNotes: fitNotes) { routine in
                    fitNotes.startRoutine(routine, on: fitNotes.selectedDate)
                }
            }
            .sheet(item: $activeExercise) { item in
                FitNotesExerciseSheet(
                    exerciseName: item.name,
                    exerciseID: item.exerciseID,
                    initialLoadKg: item.loadKg,
                    initialReps: item.reps,
                    initialRestSeconds: item.restSeconds,
                    fitNotes: fitNotes,
                    trainingStore: trainingStore,
                    onWorkoutSaved: onWorkoutSaved
                )
            }
            .alert("Save as Routine", isPresented: $showSaveRoutineAlert) {
                TextField("Routine name (e.g. Push A)", text: $routineNameDraft)
                Button("Save", action: saveDraftRoutine)
                Button("Cancel", role: .cancel) { routineNameDraft = "" }
            } message: {
                Text("Reuse today's exercises anytime with one tap.")
            }
    }

    private func handleSelection(_ selection: FitNotesExerciseSelection) {
        fitNotes.queueExercise(
            WorkoutRoutineExercise(
                exerciseName: selection.name,
                exerciseID: selection.exerciseID,
                defaultSets: 3,
                defaultReps: selection.reps ?? 10,
                defaultLoadKg: selection.loadKg,
                restSeconds: selection.restSeconds
            ),
            on: fitNotes.selectedDate
        )
        activeExercise = selection
    }

    private func saveDraftRoutine() {
        let name = routineNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task { await fitNotes.saveDayAsRoutine(name: name, from: trainingStore.state.history) }
        routineNameDraft = ""
    }
}
