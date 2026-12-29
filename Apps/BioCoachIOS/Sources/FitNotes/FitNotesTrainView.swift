import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Minimal, FitNotes-speed training log: compact date bar, today's exercises, and zero extra clutter.
struct FitNotesTrainView: View {
    @ObservedObject var trainingStore: TrainingSessionStore
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    let onWorkoutSaved: () -> Void
    let onOpenAnalytics: () -> Void
    let onOpenMilestones: () -> Void

    @State var showAddExercise = false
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
            !$0.sets.isEmpty && $0.startedAt < dayStart
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    emptyDayBody
                } else {
                    exerciseListBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .bioCanvasBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { fitNotes.shiftDay(by: -1) } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainPrevDay)
                }
                ToolbarItem(placement: .principal) {
                    dateTitleButton
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { fitNotes.shiftDay(by: 1) } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainNextDay)
                    Button(action: onOpenAnalytics) {
                        Image(systemName: "cube.transparent")
                    }
                    .accessibilityLabel("Open 3D Analytics")
                    .accessibilityIdentifier(AccessibilityID.trainAnalyticsButton)
                    Button { showRoutines = true } label: {
                        Image(systemName: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainRoutinesButton)
                    Button { showAddExercise = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainAddExerciseButton)
                }
            }
            .sheet(isPresented: $showDatePicker) { datePickerSheet }
            .modifier(FitNotesSheetsModifier(
                fitNotes: fitNotes,
                trainingStore: trainingStore,
                showAddExercise: $showAddExercise,
                showRoutines: $showRoutines,
                showSaveRoutineAlert: $showSaveRoutineAlert,
                routineNameDraft: $routineNameDraft,
                activeExercise: $activeExercise,
                onWorkoutSaved: onWorkoutSaved
            ))
        }
    }

    private var dateTitleButton: some View {
        Button { showDatePicker = true } label: {
            HStack(spacing: 4) {
                Text(dateHeading)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainDatePicker)
    }

    private var emptyDayBody: some View {
        VStack(spacing: BioSpacing.md) {
            statusBanners
            Spacer()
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
            Button(action: onOpenMilestones) {
                Label("Progress & Awards", systemImage: "trophy")
                    .font(.subheadline.weight(.medium))
            }
            Spacer()
        }
        .padding(.horizontal, BioSpacing.lg)
    }

    private var exerciseListBody: some View {
        List {
            if hasTopBanner {
                Section { statusBanners }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            Section {
                ForEach(groups) { group in
                    exerciseRow(group)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(BioColor.surfaceCard)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                Task {
                                    await fitNotes.removeExerciseGroup(
                                        group,
                                        in: trainingStore,
                                        onWorkoutSaved: onWorkoutSaved
                                    )
                                }
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                Task {
                                    await fitNotes.removeExerciseGroup(
                                        group,
                                        in: trainingStore,
                                        onWorkoutSaved: onWorkoutSaved
                                    )
                                }
                            } label: {
                                Label("Remove Exercise", systemImage: "trash")
                            }
                        }
                }
            }
            Section {
                Button { showSaveRoutineAlert = true } label: {
                    Label("Save as Routine", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BioColor.strength)
                }
                .listRowBackground(Color.clear)
                Button(action: onOpenMilestones) {
                    Label("Progress & Awards", systemImage: "trophy")
                }
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var hasTopBanner: Bool {
        trainingStore.state.mode == .offline
            || trainingStore.state.mode == .error
            || fitNotes.restTimer != nil
            || fitNotes.statusNotice != nil
    }
}
