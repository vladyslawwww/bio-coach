import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

enum FitNotesExerciseTab: String, CaseIterable, Identifiable {
    case track = "Track"
    case history = "History"
    case graph = "Graph"
    var id: String {
        rawValue
    }
}

/// FitNotes-speed exercise workspace: fast set logger, chronological history, and PR progress graph.
struct FitNotesExerciseSheet: View {
    let exerciseName: String
    let exerciseID: String?
    let initialLoadKg: Double?
    let initialReps: Int?
    let initialRestSeconds: Int?
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    @ObservedObject var trainingStore: TrainingSessionStore
    let onWorkoutSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.bioSensorySafe) private var sensorySafe
    @State var selectedTab: FitNotesExerciseTab = .track
    @State var loadKg: Double = 20
    @State var reps: Int = 10
    @State var rir: Int = 2
    @State var isWarmup = false
    @State var note = ""
    @State var restSeconds: Int = 90
    @State var editingEntry: FitNotesLoggedEntry?
    @State var showPlates = false
    @State var saveTick = 0
    @State private var didSeedInputs = false

    var loadStepKg: Double {
        let step = ExerciseCatalog.match(name: exerciseName)?.equipment.defaultLoadStepKg ?? 2.5
        return step > 0 ? step : 2.5
    }

    private var exerciseGroup: FitNotesExerciseGroup? {
        fitNotes.dayGroups(for: fitNotes.selectedDate, history: trainingStore.state.history)
            .first { group in
                if let firstSet = group.entries.first?.loggedSet {
                    return ExerciseProgressAnalytics.matches(
                        set: firstSet,
                        exerciseName: exerciseName,
                        exerciseID: exerciseID
                    )
                }
                return group.exerciseName.lowercased() == exerciseName.lowercased()
            }
    }

    var todayEntries: [FitNotesLoggedEntry] {
        exerciseGroup?.entries ?? []
    }

    var lastPriorSession: ExerciseSessionRecord? {
        let dayStart = Calendar.current.startOfDay(for: fitNotes.selectedDate)
        return ExerciseProgressAnalytics.lastSession(
            forExerciseName: exerciseName,
            exerciseID: exerciseID,
            before: dayStart,
            in: trainingStore.state.history
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $selectedTab) {
                    ForEach(FitNotesExerciseTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, BioSpacing.md)
                .padding(.vertical, BioSpacing.sm)

                switch selectedTab {
                case .track:
                    trackContent
                case .history:
                    FitNotesExerciseHistoryTab(
                        exerciseName: exerciseName,
                        exerciseID: exerciseID,
                        sessions: trainingStore.state.history
                    )
                case .graph:
                    FitNotesExerciseGraphTab(
                        exerciseName: exerciseName,
                        exerciseID: exerciseID,
                        sessions: trainingStore.state.history
                    )
                }
            }
            .bioCanvasBackground()
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showPlates) {
                PlateCalculatorSheet(workingLoadKg: loadKg) { showPlates = false }
            }
            .sensoryFeedback(.success, trigger: saveTick) { _, _ in !sensorySafe }
            .onAppear(perform: seedInitialInputs)
        }
    }

    private var trackContent: some View {
        ScrollView {
            VStack(spacing: BioSpacing.md) {
                if let prior = lastPriorSession {
                    lastSessionStrip(prior)
                }
                if let target = exerciseGroup?.target {
                    FitNotesSessionTargetCard(
                        target: target,
                        today: todayEntries.map(\.loggedSet),
                        prior: lastPriorSession?.sets ?? [],
                        loadStepKg: loadStepKg,
                        onApply: { loadKg = $0 }
                    )
                }
                inputCard
                todaySetsCard
            }
            .padding(BioSpacing.md)
        }
    }

    private func seedInitialInputs() {
        guard !didSeedInputs else { return }
        didSeedInputs = true
        restSeconds = initialRestSeconds ?? fitNotes.trainingStyle.defaultRestSeconds
        if let lastToday = todayEntries.last?.loggedSet {
            loadKg = lastToday.loadKg
            reps = lastToday.reps
            rir = lastToday.rir
        } else if let target = exerciseGroup?.target {
            loadKg = target.defaultLoadKg ?? lastPriorSession?.sets.last?.loadKg ?? 20
            reps = target.defaultReps
            rir = target.targetRIR ?? fitNotes.trainingStyle.preferredRIR
        } else if
            let lastPrior = lastPriorSession?.sets.last(where: { !$0.isWarmup })
            ?? lastPriorSession?.sets.last
        {
            loadKg = lastPrior.loadKg
            reps = lastPrior.reps
            rir = lastPrior.rir
        } else {
            loadKg = initialLoadKg ?? 20
            reps = initialReps ?? fitNotes.trainingStyle.repRangeMax
            rir = fitNotes.trainingStyle.preferredRIR
        }
    }

    func formatKg(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
