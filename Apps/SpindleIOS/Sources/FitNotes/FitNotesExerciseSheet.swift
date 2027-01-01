import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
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
    var equipment: FitNotesExerciseSelection?
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    @ObservedObject var trainingStore: TrainingSessionStore
    let voice: VoiceInputStore
    let onWorkoutSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @State var selectedTab: FitNotesExerciseTab = .track
    @State var loadKg: Double = 20
    @State var reps: Int = 10
    @State var rir: Int = 2
    @State var isWarmup = false
    @State var category: TrainingExerciseCategory?
    @State var gymID: String?
    @State var machineID: String?
    @State var machineSettings: [MachineSettingDraft] = []
    @State var showEquipmentDetails = false
    @State var note = ""
    @State var restSeconds: Int = 90
    @State var editingEntry: FitNotesLoggedEntry?
    @State var showPlates = false
    @State var saveTick = 0
    @State var didSeedInputs = false
    @State var voiceNotice: String?

    var loadStepKg: Double {
        if let step = selectedMachine?.loadIncrementKg, step > 0 {
            return step
        }
        let step = ExerciseCatalog.match(name: exerciseName)?.equipment.defaultLoadStepKg ?? 2.5
        return step > 0 ? step : 2.5
    }

    var exerciseGroup: FitNotesExerciseGroup? {
        fitNotes.dayGroups(for: fitNotes.selectedDate, history: trainingStore.state.history)
            .first { group in
                if let firstSet = group.entries.first?.loggedSet {
                    return firstSet.isExercise(named: exerciseName, id: exerciseID)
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
                .padding(.horizontal, SpindleSpacing.md)
                .padding(.vertical, SpindleSpacing.sm)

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
            .spindleCanvasBackground()
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VoiceSetBar(voice: voice, prompt: "Say the set, such as “80 for 8”.", notice: $voiceNotice)
            }
            .modifier(VoiceLifecycle(voice: voice, isCovered: showPlates))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Say the set", systemImage: "mic", action: sayTheSet)
                        .disabled(voice.phase != .idle || selectedTab != .track)
                        .accessibilityIdentifier(AccessibilityID.exerciseVoiceButton)
                }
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
            VStack(spacing: SpindleSpacing.lg) {
                setProgress
                inputCard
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
                todaySetsCard
            }
            .padding(SpindleSpacing.lg)
            // What is being said fills this form, so nothing is logged or edited until it has arrived.
            .disabled(voice.phase != .idle)
        }
    }

    func formatKg(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
