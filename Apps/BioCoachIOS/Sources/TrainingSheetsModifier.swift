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
                let isEditingLoggedSet = store.state.draft.editingSetID != nil
                let plannedDayIndex = store.state.draft.plannedDay?.dayIndex
                let slotID = store.state.draft.activeSlotID
                store.selectCatalogExercise(definition)
                if !isEditingLoggedSet, let dayIndex = plannedDayIndex, let slotID {
                    Task {
                        await hypertrophy.swapPlannedExercise(
                            dayIndex: dayIndex,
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
