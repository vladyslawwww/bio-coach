import SpindleDomain
import SwiftUI

/// Today's session: sets done, then each exercise with what was lifted.
struct FitNotesTrainView: View {
    @ObservedObject var trainingStore: TrainingSessionStore
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    let voice: VoiceInputStore
    let preferredMVSMinutes: Int
    let navigator: SpindleNavigator
    let onWorkoutSaved: () -> Void

    @State var showAddExercise = false
    @State var showRoutines = false
    @State var showDatePicker = false
    @State var showSaveRoutineAlert = false
    @State var routineNameDraft = ""
    @State var activeExercise: FitNotesExerciseSelection?
    @State var saidSet: SpokenSet?
    @State var voiceNotice: String?

    var groups: [FitNotesExerciseGroup] {
        fitNotes.dayGroups(for: fitNotes.selectedDate, history: trainingStore.state.history)
    }

    var hasPreviousWorkout: Bool {
        let dayStart = fitNotes.calendar.startOfDay(for: fitNotes.selectedDate)
        return trainingStore.state.history.contains {
            $0.sets.isEmpty == false && $0.startedAt < dayStart
        }
    }

    var body: some View {
        exerciseListBody
            .spindleCanvasBackground()
            .navigationTitle("Training")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Say a set", systemImage: "mic", action: sayASet)
                        .disabled(voice.phase != .idle)
                        .accessibilityIdentifier(AccessibilityID.trainVoiceButton)
                    Button("Add exercise", systemImage: "plus") { showAddExercise = true }
                        .accessibilityIdentifier(AccessibilityID.trainAddExerciseButton)
                    Menu("More", systemImage: "ellipsis") {
                        Button("Workout routines") { showRoutines = true }
                            .accessibilityIdentifier(AccessibilityID.trainRoutinesButton)
                        if !groups.isEmpty {
                            Button("Save as routine") { showSaveRoutineAlert = true }
                        }
                        Button("Gyms") { navigator.present(.gyms) }
                            .accessibilityIdentifier(AccessibilityID.trainGymsButton)
                        Button("Training history") { navigator.present(.analytics(.training)) }
                            .accessibilityIdentifier(AccessibilityID.trainAnalyticsButton)
                    }
                    .accessibilityIdentifier(AccessibilityID.trainMoreMenu)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VoiceSetBar(
                    voice: voice,
                    prompt: "Say a set, such as “bench 80 for 8”.",
                    notice: $voiceNotice
                )
            }
            .modifier(VoiceLifecycle(voice: voice, isCovered: isCovered))
            .sheet(isPresented: $showDatePicker) { datePickerSheet }
            .onChange(of: activeExercise != nil) { _, isOpen in fitNotes.isLoggingExercise = isOpen }
            .onDisappear { fitNotes.isLoggingExercise = false }
            .modifier(FitNotesSheetsModifier(
                fitNotes: fitNotes,
                trainingStore: trainingStore,
                defaultMVSMinutes: preferredMVSMinutes,
                showAddExercise: $showAddExercise,
                showRoutines: $showRoutines,
                showSaveRoutineAlert: $showSaveRoutineAlert,
                routineNameDraft: $routineNameDraft,
                activeExercise: $activeExercise,
                saidSet: $saidSet,
                voice: voice,
                onWorkoutSaved: onWorkoutSaved
            ))
    }

    var emptyDay: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.md) {
            Text(fitNotes.isSelectedToday ? "Nothing logged yet." : "No training that day.")
                .font(SpindleType.display(.largeTitle))
                .accessibilityIdentifier(AccessibilityID.trainEmptyState)
            Text("Start from a saved routine, or pick one exercise.")
                .foregroundStyle(SpindlePalette.inkMuted)
            Button("Start a routine") { showRoutines = true }
                .buttonStyle(SpindlePrimaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.trainEmptyRoutinesButton)
            HStack(spacing: SpindleSpacing.sm) {
                Button("Pick an exercise") { showAddExercise = true }
                    .accessibilityIdentifier(AccessibilityID.trainEmptyAddButton)
                if hasPreviousWorkout {
                    Button("Copy last") {
                        fitNotes.copyLastWorkout(to: fitNotes.selectedDate, from: trainingStore.state.history)
                    }
                }
            }
            .buttonStyle(SpindleSecondaryButtonStyle())
        }
        .foregroundStyle(SpindlePalette.ink)
    }
}
