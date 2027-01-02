import SpindleDomain
import SwiftUI

/// Presents FitNotes exercise picker, routines sheet, active exercise logger, and save-as-routine alert.
struct FitNotesSheetsModifier: ViewModifier {
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    @ObservedObject var trainingStore: TrainingSessionStore
    let defaultMVSMinutes: Int
    @Binding var showAddExercise: Bool
    @Binding var showRoutines: Bool
    @Binding var showSaveRoutineAlert: Bool
    @Binding var routineNameDraft: String
    @Binding var activeExercise: FitNotesExerciseSelection?
    /// A set said for an exercise the user still has to pick.
    @Binding var saidSet: SpokenSet?
    let voice: VoiceInputStore
    let onWorkoutSaved: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showAddExercise, onDismiss: forgetSaidSet) {
                FitNotesAddExerciseSheet(
                    history: trainingStore.state.history,
                    gymPreferences: trainingStore.state.gyms,
                    onSelect: handleSelection,
                    query: saidSet?.exercise ?? ""
                )
            }
            .sheet(isPresented: $showRoutines) {
                FitNotesRoutinesSheet(
                    fitNotes: fitNotes,
                    defaultMVSMinutes: defaultMVSMinutes
                ) { routine, isMVS in
                    fitNotes.startRoutine(
                        routine,
                        on: fitNotes.selectedDate,
                        replaceExisting: isMVS,
                        isMinimumViableSession: isMVS
                    )
                }
            }
            .sheet(item: $activeExercise) { item in
                FitNotesExerciseSheet(
                    exerciseName: item.name,
                    exerciseID: item.exerciseID,
                    initialLoadKg: item.loadKg,
                    initialReps: item.reps,
                    initialRestSeconds: item.restSeconds,
                    equipment: item,
                    fitNotes: fitNotes,
                    trainingStore: trainingStore,
                    voice: voice,
                    onWorkoutSaved: onWorkoutSaved
                )
            }
            .alert("Save as routine", isPresented: $showSaveRoutineAlert) {
                TextField("Routine name (e.g. Push A)", text: $routineNameDraft)
                Button("Save", action: saveDraftRoutine)
                Button("Cancel", role: .cancel) { routineNameDraft = "" }
            } message: {
                Text("Reuse today's exercises anytime with one tap.")
            }
    }

    private func forgetSaidSet() {
        saidSet = nil
    }

    private func handleSelection(_ selection: FitNotesExerciseSelection) {
        var opened = fitNotes.adding(selection)
        opened.said = saidSet
        activeExercise = opened
    }

    private func saveDraftRoutine() {
        let name = routineNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task { await fitNotes.saveDayAsRoutine(name: name, from: trainingStore.state.history) }
        routineNameDraft = ""
    }
}
