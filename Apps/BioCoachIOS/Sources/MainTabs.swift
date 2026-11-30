import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(RecoveryReminderNotificationController.enabledPreferenceKey)
    private var recoveryRemindersEnabled = false
    @AppStorage(RecoveryReminderNotificationController.quietStartPreferenceKey)
    private var quietStartHour = 22
    @AppStorage(RecoveryReminderNotificationController.quietEndPreferenceKey)
    private var quietEndHour = 7
    @AppStorage(RecoveryReminderNotificationController.discreetPreviewPreferenceKey)
    private var discreetRecoveryPreviews = false
    @State private var scenario: AppLaunchScenario
    @State private var health: HealthStore
    @State private var wellness: WellnessRoutineStore
    @State private var workouts: [WorkoutSession] = []
    @State private var planChanges: [ActivityPlanChange] = []
    @State private var savedPlans: [PlannedActivityBlock] = []
    @State private var reminderModel = RecoveryReminderViewModel()
    private let starterWeek: StarterWeek?
    @State var selectedTab: Int
    @State var showsCheckIn = false
    @State private var hasLoadedWidgetInputs = false
    @State private var workoutRefreshGeneration = 0
    private let loadsDeviceWorkouts: Bool
    private let planRepository: any ActivityPlanStoring
    private let initialActivityPlans: [PlannedActivityBlock]
    private let calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)?
    init(
        initialScenario: AppLaunchScenario,
        health: HealthStore,
        loadsDeviceWorkouts: Bool,
        starterWeek: StarterWeek? = nil,
        planRepository: (any ActivityPlanStoring)? = nil,
        initialActivityPlans: [PlannedActivityBlock] = []
    ) {
        self.loadsDeviceWorkouts = loadsDeviceWorkouts
        self.starterWeek = starterWeek
        self.planRepository = planRepository ?? ActivityPlanRepository.local
        self.initialActivityPlans = initialActivityPlans
        calendarSource = initialScenario == .calendarStarterWeek
            ? InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "synthetic-training", title: "Training")]
            )
            : nil
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _wellness = State(initialValue: WellnessRoutineStore())
        _selectedTab = State(initialValue: initialScenario
            .isHealthTab ? 1 :
            ((initialScenario == .starterWeekPlan || initialScenario == .calendarStarterWeek ||
                    initialScenario == .shortNightWindDown ||
                    initialScenario == .missedSessionRecovery) ? 3 : 0))
    }

    private var snapshots: [DailyHealthSnapshot] {
        guard scenario == .empty else { return scenario.initialSnapshots }
        let trainingDays = workouts.map { session in
            let day = Calendar.current.startOfDay(for: session.startedAt)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: .current),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                workouts: [session]
            )
        }
        return HealthSnapshotMerger().merge(health.snapshots + trainingDays)
    }

    var body: some View {
        lifecycleContent
    }

    private var tabView: some View {
        TabView(selection: $selectedTab) {
            todayDashboard
                .tabItem { Label("Today", systemImage: "gauge") }
                .tag(0)
            HealthView(store: health, workouts: workouts, showsCheckIn: $showsCheckIn)
                .tabItem { Label("Health", systemImage: "heart") }
                .tag(1)
            TrainingView(
                starterRecommendation: starterWeek?.nextSession?.recommendation,
                onWorkoutSaved: { Task { await refreshWorkouts() } }
            )
            .tabItem { Label("Training", systemImage: "dumbbell") }
            .tag(2)
            NavigationStack {
                CalendarPlanView(
                    persists: scenario != .missedSessionRecovery,
                    startsOffline: scenario == .missedSessionRecovery,
                    workouts: snapshots.flatMap(\.workouts),
                    importedActivities: snapshots.flatMap(\.importedActivities),
                    starterWeek: starterWeek,
                    repository: planRepository,
                    initialPlans: initialActivityPlans,
                    calendarSource: calendarSource,
                    sleep: snapshots.compactMap(\.sleep).last,
                    sleepEvidenceDay: snapshots.last(where: { $0.sleep != nil })?.day,
                    onOpenTraining: { selectedTab = 2 }
                )
            }
            .tabItem { Label("Plan", systemImage: "calendar") }
            .tag(3)
        }
    }

    private var lifecycleContent: some View {
        tabView
            .onOpenURL(perform: openTodayWidgetLink)
            .task {
                await health.loadOnAppear()
                await refreshWorkouts()
                await refreshPlanChanges()
                hasLoadedWidgetInputs = true
                await refreshRecoveryReminders()
            }
            .onChange(of: widgetSnapshot) { _, snapshot in
                TodayWidgetSync.publish(snapshot)
            }
            .onReceive(NotificationCenter.default
                .publisher(for: UIApplication.significantTimeChangeNotification))
            { _ in
                TodayWidgetSync.publish(widgetSnapshot, refreshTimeline: true)
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                Task { await refreshWorkouts() }
            }
            .onChange(of: health.todaySnapshot) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: health.manualByDayId) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: health.reviewedNutritionDayIDs) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: recoveryRemindersEnabled) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: quietStartHour) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: quietEndHour) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: discreetRecoveryPreviews) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: savedPlans) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: workouts) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderOpened),
                perform: handleReminderOpened
            )
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderSnoozed),
                perform: handleReminderSnoozed
            )
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderSettingsChanged)
            ) { _ in
                Task { await refreshRecoveryReminders() }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            ) { _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task {
                        await refreshWorkouts()
                        await refreshPlanChanges()
                        await refreshRecoveryReminders()
                    }
                }
            }
            .onChange(of: selectedTab) {
                selectedTabDidChange()
            }
    }
}

private extension ContentView {
    var todayDashboard: some View {
        let todaysPlans = savedPlans.filter {
            health.calendar.isDate($0.startDate, inSameDayAs: health.now())
        }
        return DashboardView(
            scenario: $scenario,
            selectedTab: $selectedTab,
            snapshots: snapshots,
            starterWeek: starterWeek,
            activityPlans: savedPlans,
            todayPlans: todaysPlans,
            planChanges: planChanges,
            canUndoPlanChange: canUndoPlanChange,
            onUndoPlanChange: undoPlanChange,
            wellnessStore: wellness,
            recoveryActions: RecoveryReminderActionsPresentation(
                actions: reminderModel.actions,
                onOpen: openRecoveryAction,
                onSkip: skipRecoveryAction
            ),
            hasSavedCheckIn: health.hasSavedManualCheckIn,
            onQuickCheckIn: {
                selectedTab = 1
                showsCheckIn = true
            }
        )
    }

    func handleReminderOpened(_ notification: Notification) {
        selectedTab = 0
        guard let dayID = notification.userInfo?["dayID"] as? String else { return }
        Task {
            do {
                try await reminderModel.acknowledge(dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not update recovery reminder status."
            }
        }
    }

    func handleReminderSnoozed(_ notification: Notification) {
        guard let dayID = notification.userInfo?["dayID"] as? String else { return }
        Task {
            do {
                try await reminderModel.snoozed(dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not snooze this recovery reminder."
            }
        }
    }

    func selectedTabDidChange() {
        guard selectedTab == 0 || selectedTab == 3 else { return }
        Task {
            await refreshWorkouts()
            await refreshPlanChanges()
            await refreshRecoveryReminders()
        }
    }

    private var widgetSnapshot: TodayWidgetSnapshot? {
        guard loadsDeviceWorkouts, hasLoadedWidgetInputs else { return nil }
        let date = health.now()
        let calendar = health.calendar
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        let recordedWorkouts = workouts + health.snapshots.flatMap(\.workouts)
        return TodayWidgetSnapshot(
            date: date,
            calendar: calendar,
            hasCheckIn: health.manualByDayId[dayID] != nil,
            hasWorkout: recordedWorkouts.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
        )
    }

    private func refreshWorkouts() async {
        guard loadsDeviceWorkouts else { return }
        workoutRefreshGeneration += 1
        let generation = workoutRefreshGeneration
        do {
            let savedWorkouts = try await TrainingSessionStore.localRepository.fetchAll()
            guard generation == workoutRefreshGeneration else { return }
            workouts = savedWorkouts
        } catch {
            guard generation == workoutRefreshGeneration else { return }
            health.bannerMessage = "Could not load saved workouts."
        }
    }

    private func refreshPlanChanges() async {
        do {
            planChanges = try await planRepository.fetchChanges()
            savedPlans = try await planRepository.fetchAll()
        } catch {
            health.bannerMessage = "Could not load saved plan changes."
        }
    }

    private var canUndoPlanChange: Bool {
        guard let change = planChanges.last, change.canUndo else { return false }
        return savedPlans.first(where: { $0.id == change.planID }) == change.after
    }

    private func undoPlanChange(_ change: ActivityPlanChange) {
        Task {
            do {
                _ = try await planRepository.undo(changeID: change.id, changedAt: Date(), undoID: UUID())
                await refreshPlanChanges()
            } catch {
                health.bannerMessage = "This plan changed again, so the undo is no longer current."
                await refreshPlanChanges()
            }
        }
    }

    private func refreshRecoveryReminders() async {
        guard loadsDeviceWorkouts else { return }
        let preferences = RecoveryReminderPreferences(
            enabled: recoveryRemindersEnabled,
            quietHours: RecoveryQuietHours(startHour: quietStartHour, endHour: quietEndHour),
            discreetPreview: discreetRecoveryPreviews
        )
        do {
            try await reminderModel.refresh(
                health: health,
                plans: savedPlans,
                planChanges: planChanges,
                workouts: workouts + snapshots.flatMap(\.workouts),
                preferences: preferences
            )
        } catch {
            health.bannerMessage = "Could not update recovery reminders."
        }
    }

    private func openRecoveryAction(_ action: RecoveryReminderAction) {
        switch action.destination {
        case .dailyCheckIn:
            selectedTab = 1
            showsCheckIn = true
        case .nutritionEvidence:
            selectedTab = 1
        case .recoveryPlan:
            selectedTab = 3
        }
        Task {
            do {
                try await reminderModel.acknowledge(dayID: health.currentDayId)
            } catch {
                health.bannerMessage = "Could not update recovery reminder status."
            }
        }
    }
}

private extension ContentView {
    func skipRecoveryAction(_ actionID: String) {
        let dayID = health.currentDayId
        Task {
            do {
                try await reminderModel.skip(actionID: actionID, dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not skip this recovery action."
            }
        }
    }
}
