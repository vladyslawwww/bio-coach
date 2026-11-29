import BioCoachDomain
import BioCoachSync
import SwiftUI

struct ContentView: View {
    @State private var scenario: AppLaunchScenario
    @State private var health: HealthStore
    @State private var workouts: [WorkoutSession] = []
    @State private var selectedTab: Int
    @State private var showsCheckIn = false
    private let loadsDeviceWorkouts: Bool
    init(initialScenario: AppLaunchScenario, health: HealthStore, loadsDeviceWorkouts: Bool) {
        self.loadsDeviceWorkouts = loadsDeviceWorkouts
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _selectedTab = State(initialValue: initialScenario.isHealthTab ? 1 : 0)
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
        TabView(selection: $selectedTab) {
            DashboardView(scenario: $scenario, selectedTab: $selectedTab, snapshots: snapshots)
                .tabItem { Label("Today", systemImage: "gauge") }
                .tag(0)
            HealthView(store: health, showsCheckIn: $showsCheckIn)
                .tabItem { Label("Health", systemImage: "heart") }
                .tag(1)
            TrainingView()
                .tabItem { Label("Training", systemImage: "dumbbell") }
                .tag(2)
            NavigationStack { CalendarPlanView(workouts: snapshots.flatMap(\.workouts)) }
                .tabItem { Label("Plan", systemImage: "calendar") }
                .tag(3)
        }
        .onOpenURL(perform: openTodayWidgetLink)
        .task {
            await health.loadOnAppear()
            await refreshWorkouts()
        }
        .onChange(of: selectedTab) {
            if selectedTab == 0 || selectedTab == 3 {
                Task { await refreshWorkouts() }
            }
        }
    }

    private func openTodayWidgetLink(_ url: URL) {
        switch TodayWidgetLink(url: url) {
        case .today:
            selectedTab = 0
        case .checkIn:
            selectedTab = 1
            showsCheckIn = true
        case .training:
            selectedTab = 2
        case nil:
            break
        }
    }

    private func refreshWorkouts() async {
        guard loadsDeviceWorkouts else { return }
        do {
            workouts = try await TrainingSessionStore.localRepository.fetchAll()
        } catch {
            health.bannerMessage = "Could not load saved workouts."
        }
    }
}
