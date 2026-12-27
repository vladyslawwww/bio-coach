import BioCoachDomain
import SwiftUI

/// Presents Meso Builder, Volume Landmarks, Exercise Catalog, and Plate Calculator sheets for TrainingView.
struct TrainingSheetsModifier: ViewModifier {
    @ObservedObject var store: TrainingSessionStore
    @ObservedObject var hypertrophy: HypertrophyStore
    @Binding var showMesoBuilder: Bool
    @Binding var showVolumeLandmarks: Bool
    @Binding var showExercisePicker: Bool
    @Binding var showPlateCalculator: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showMesoBuilder) { mesoBuilderSheet }
            .sheet(isPresented: $showVolumeLandmarks) { volumeSheet }
            .sheet(isPresented: $showExercisePicker) { exercisePickerSheet }
            .sheet(isPresented: $showPlateCalculator) { plateCalculatorSheet }
    }

    private var mesoBuilderSheet: some View {
        MesoBuilderSheet(
            existingPlan: hypertrophy.mesocycle,
            isPersisting: hypertrophy.isPersisting,
            errorMessage: hypertrophy.persistenceError,
            onSave: { template, weeks, focus, restart in
                Task {
                    let saved = await hypertrophy.saveMesocycle(
                        template: template,
                        totalWeeks: weeks,
                        focusMuscle: focus,
                        restart: restart
                    )
                    if saved {
                        showMesoBuilder = false
                    }
                }
            },
            onClear: {
                Task {
                    if await hypertrophy.clearMesocycle() {
                        showMesoBuilder = false
                    }
                }
            },
            onCancel: {
                hypertrophy.persistenceError = nil
                showMesoBuilder = false
            }
        )
    }

    private var volumeSheet: some View {
        VolumeLandmarksView(
            report: hypertrophy.weeklyReport(sessions: store.state.history),
            onDone: { showVolumeLandmarks = false }
        )
    }

    private var exercisePickerSheet: some View {
        ExercisePickerSheet(
            currentExerciseName: store.state.draft.exerciseName,
            jointPainFlagged: hypertrophy.hasElevatedJointPain,
            onSelect: { definition in
                guard !store.state.isSaving, !hypertrophy.isPersisting else { return }
                let isEditingLoggedSet = store.state.draft.editingSetID != nil
                let context = store.state.draft.plannedSession
                let slotID = store.state.draft.activeSlotID
                store.selectCatalogExercise(definition)
                if !isEditingLoggedSet, let context, let slotID {
                    Task {
                        await hypertrophy.swapPlannedExercise(
                            context: context,
                            slotID: slotID,
                            replacement: definition
                        )
                    }
                }
                showExercisePicker = false
            },
            onCancel: { showExercisePicker = false }
        )
    }

    private var plateCalculatorSheet: some View {
        PlateCalculatorSheet(
            workingLoadKg: store.state.draft.loadKg,
            onDone: { showPlateCalculator = false }
        )
    }
}
