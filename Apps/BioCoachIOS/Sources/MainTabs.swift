import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

/// Minimal 3-tab ADR-0012 root: Train (FitNotes), Coach (BYOK AI harness), Health (1-tap glance).
struct MainTabsView: View {
    @AppStorage(SensorySafePreference.storageKey) private var sensorySafeMode = false
    @State private var selectedTab: Int
    @State private var analyticsSheetLens: AnalyticsLens?
    @State private var showMilestones = false
    @State private var goals: ProgressGoalStore
    @State private var health: HealthStore
    @State private var wellness: WellnessRoutineStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var measurements: MeasurementCheckInStore
    @State private var planWriteQueue = PlanWriteQueue()
    @StateObject private var trainingStore: TrainingSessionStore
    @StateObject private var fitNotes: FitNotesWorkoutStore
    @StateObject private var coachStore: CoachHarnessStore
    private let planRepository: any ActivityPlanStoring
    private let styleRepository: any TrainingStyleRepositoryProtocol
    private let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    private let scenario: AppLaunchScenario?

    init(scenario: AppLaunchScenario?, health: HealthStore) {
        self.scenario = scenario
        _selectedTab = State(initialValue: scenario?.defaultTab ?? 0)
        _health = State(initialValue: health)
        _goals =
            State(initialValue: ProgressGoalStore(repository: scenario == nil ? .local :
                    ProgressGoalRepository()))
        _measurements = State(initialValue: MeasurementCheckInStore(
            repository: scenario == nil ? MeasurementCheckInRepository
                .local : MeasurementCheckInRepository(file: nil),
            healthSource: health.dataSource
        ))
        _wellness = State(initialValue: scenario == nil
            ? WellnessRoutineStore()
            : WellnessRoutineStore(repository: WellnessRoutineRepository(file: nil)))
        let resolvedTraining = TrainingSessionStore(scenario: scenario ?? .empty)
        _trainingStore = StateObject(wrappedValue: resolvedTraining)
        _fitNotes = StateObject(wrappedValue: FitNotesWorkoutStore())
        let resolvedStyleRepo: any TrainingStyleRepositoryProtocol = scenario == nil
            ? FileTrainingStyleRepository.local
            : InMemoryTrainingStyleRepository()
        styleRepository = resolvedStyleRepo
        calendarSource = scenario == nil
            ? EventKitCalendarDataSource()
            : InMemoryCalendarDataSource(status: .denied)
        _coachStore = StateObject(wrappedValue: Self.makeCoachStore(
            for: scenario,
            styleRepo: resolvedStyleRepo
        ))
        planRepository = scenario == nil ? ActivityPlanRepository.local : ActivityPlanRepository(file: nil)
    }

    var body: some View {
        let executor = BioCoachAppToolExecutor(
            trainingStore: trainingStore,
            fitNotes: fitNotes,
            health: health,
            wellness: wellness,
            measurements: measurements,
            goals: goals,
            planRepository: planRepository,
            memoryRepository: scenario == nil
                ? FileCoachMemoryRepository.local
                : InMemoryCoachMemoryRepository(),
            styleRepository: styleRepository,
            calendarSource: calendarSource,
            planWriteQueue: planWriteQueue,
            approve: { await coachStore.approveTool($0) },
            onDataChanged: { publishWidgetSnapshot() }
        )

        TabView(selection: $selectedTab) {
            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                onWorkoutSaved: { publishWidgetSnapshot() },
                onOpenAnalytics: { analyticsSheetLens = .training },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Train", systemImage: "dumbbell.fill") }
            .tag(0)

            CoachChatView(store: coachStore, executor: executor)
                .tabItem { Label("Coach", systemImage: "sparkles") }
                .tag(1)

            MinimalHealthView(
                health: health,
                wellness: wellness,
                measurements: measurements,
                goals: goals,
                sensorySafeMode: $sensorySafeMode,
                onOpenAnalytics: { lens in analyticsSheetLens = lens },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Health", systemImage: "heart.fill") }
            .tag(2)
        }
        .tint(BioColor.strength)
        .sheet(isPresented: $showMilestones) {
            ProgressMilestonesSheet(milestones: executor.progressMilestones(), goals: goals)
                .environment(\.bioSensorySafe, sensorySafeMode)
        }
        .sheet(item: $analyticsSheetLens) { lens in
            AnalyticsExplorerView(
                initialLens: lens,
                trainingStore: trainingStore,
                health: health,
                wellness: wellness,
                measurements: measurements,
                goals: goals,
                onAskCoach: { prompt in
                    coachStore.pendingPromptDraft = prompt
                    selectedTab = 1
                }
            )
            .environment(\.bioSensorySafe, sensorySafeMode)
        }
        .environment(\.bioSensorySafe, sensorySafeMode)
        .task {
            coachStore.onTrainingStyleChanged = { [fitNotes] updated in
                fitNotes.applyTrainingStyle(updated)
            }
            await goals.refresh()
            await fitNotes.loadRoutines()
            do {
                if let savedStyle = try await styleRepository.load() {
                    fitNotes.applyTrainingStyle(savedStyle)
                }
            } catch {}
            await trainingStore.loadHistory()
            await health.loadOnAppear()
            await wellness.refresh()
            await measurements.refresh()
            publishWidgetSnapshot()
        }
        .task(id: scenePhase == .active && health.authStatus.canQueryHealthData
            && health.sourceConnections.shouldFetchAppleHealth)
        {
            guard
                scenePhase == .active, health.authStatus.canQueryHealthData,
                health.sourceConnections.shouldFetchAppleHealth else { return }
            await measurements.syncWeighIns(from: health.dataSource, through: health.now())
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                .receive(on: DispatchQueue.main)
        ) { _ in
            Task {
                await trainingStore.loadHistory()
                publishWidgetSnapshot()
            }
        }
    }

    private func publishWidgetSnapshot() {
        let now = Date()
        let hasWorkout = trainingStore.state.history.contains {
            Calendar.current.isDate($0.startedAt, inSameDayAs: now)
        }
        let snapshot = TodayWidgetSnapshot(
            date: now,
            calendar: .current,
            hasCheckIn: health.todaySnapshot?.mood != nil,
            hasWorkout: hasWorkout
        )
        TodayWidgetSync.publish(snapshot)
    }
}
