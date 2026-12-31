import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Minimal, FitNotes-speed training log: compact date bar, today's exercises, and zero extra clutter.
struct FitNotesTrainView: View {
    @ObservedObject var trainingStore: TrainingSessionStore
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    let motivation: DailyMotivationSnapshot
    let preferredMVSMinutes: Int
    let onWorkoutSaved: () -> Void
    let onOpenAnalytics: () -> Void
    let onOpenMilestones: () -> Void
    let askCoach: (String) -> Void

    @State var showAddExercise = false
    @State private var showGyms = false
    @State var showRoutines = false
    @State var showDatePicker = false
    @State var showSaveRoutineAlert = false
    @State var routineNameDraft = ""
    @State var activeExercise: FitNotesExerciseSelection?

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
        NavigationStack {
            VStack(spacing: 0) {
                dateSwitcher
                if groups.isEmpty {
                    ScrollView {
                        weeklyCard.padding(.horizontal, BioSpacing.lg)
                        emptyDayBody.padding(.top, BioSpacing.xl)
                    }
                } else {
                    exerciseListBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .bioCanvasBackground()
            .navigationTitle("Train")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Gym Profiles", systemImage: "building.2") { showGyms = true }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onOpenAnalytics) {
                        Image(systemName: "cube.transparent")
                    }
                    .accessibilityLabel("Open 3D Analytics")
                    .accessibilityIdentifier(AccessibilityID.trainAnalyticsButton)
                    Button { showRoutines = true } label: {
                        Label("Routines", systemImage: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainRoutinesButton)
                    Button { showAddExercise = true } label: {
                        Label("Add Exercise", systemImage: "plus")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainAddExerciseButton)
                }
            }
            .sheet(isPresented: $showGyms) {
                FitNotesGymProfilesSheet(store: trainingStore, askCoach: askCoach)
            }
            .sheet(isPresented: $showDatePicker) { datePickerSheet }
            .modifier(FitNotesSheetsModifier(
                fitNotes: fitNotes,
                trainingStore: trainingStore,
                defaultMVSMinutes: preferredMVSMinutes,
                showAddExercise: $showAddExercise,
                showRoutines: $showRoutines,
                showSaveRoutineAlert: $showSaveRoutineAlert,
                routineNameDraft: $routineNameDraft,
                activeExercise: $activeExercise,
                onWorkoutSaved: onWorkoutSaved
            ))
        }
    }

    private var emptyDayBody: some View {
        VStack(spacing: BioSpacing.md) {
            statusBanners
            Image(systemName: "dumbbell.fill")
                .font(.title2.weight(.semibold))
                .bioIconBadge(color: BioColor.strength, size: 56)
            Text(fitNotes.isSelectedToday ? "No workout logged" : "Rest day")
                .font(.title3.weight(.semibold))
                .accessibilityIdentifier(AccessibilityID.trainEmptyState)
            Button { showAddExercise = true } label: {
                Label("Add Exercise", systemImage: "plus")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
            .frame(maxWidth: 220)
            .accessibilityIdentifier(AccessibilityID.trainEmptyAddButton)

            HStack(spacing: BioSpacing.lg) {
                Button("Start Routine") { showRoutines = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BioColor.strength)
                    .accessibilityIdentifier(AccessibilityID.trainEmptyRoutinesButton)
                if hasPreviousWorkout {
                    Button("Copy Last") {
                        fitNotes.copyLastWorkout(to: fitNotes.selectedDate, from: trainingStore.state.history)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, BioSpacing.lg)
    }
}
