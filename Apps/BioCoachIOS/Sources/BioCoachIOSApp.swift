import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

enum AccessibilityID {
    // Root Navigation & Dashboard
    static let healthTab = "biocoach.tab.health"
    static let rootTitle = "biocoach.root.title"
    static let overallScore = "biocoach.root.overallScore"
    static let statusBanner = "biocoach.root.statusBanner"
    static let quickLogButton = "biocoach.root.quickLogButton"
    static let undoLogButton = "biocoach.root.undoLogButton"
    static let retryButton = "biocoach.root.retryButton"

    // Health Screen
    static let healthTitle = "biocoach.health.title"
    static let healthStatusBanner = "biocoach.health.statusBanner"
    static let healthPermissionBanner = "biocoach.health.permissionBanner"
    static let healthRequestAuthButton = "biocoach.health.requestAuthButton"
    static let healthStepsMetric = "biocoach.health.stepsMetric"
    static let healthEnergyMetric = "biocoach.health.energyMetric"
    static let healthSleepMetric = "biocoach.health.sleepMetric"
    static let healthHeartMetric = "biocoach.health.heartMetric"
    static let healthNutritionMetric = "biocoach.health.nutritionMetric"
    static let healthFitatuBadge = "biocoach.health.fitatuBadge"
    static let healthMoodStepper = "biocoach.health.moodStepper"
    static let healthEnergyStepper = "biocoach.health.energyStepper"
    static let healthStressStepper = "biocoach.health.stressStepper"
    static let healthCaloriesField = "biocoach.health.caloriesField"
    static let healthProteinField = "biocoach.health.proteinField"
    static let healthCarbsField = "biocoach.health.carbsField"
    static let healthFatField = "biocoach.health.fatField"
    static let healthSaveButton = "biocoach.health.saveButton"
    static let healthEditButton = "biocoach.health.editButton"
    static let healthDeleteButton = "biocoach.health.deleteButton"
    static let healthCancelEditButton = "biocoach.health.cancelEditButton"
    static let healthUndoDeleteButton = "biocoach.health.undoDeleteButton"
    static let healthRetryButton = "biocoach.health.retryButton"
}

@main
struct BioCoachIOSApp: App {
    private let launchScenario = AppLaunchScenario.current()

    var body: some Scene {
        WindowGroup {
            ContentView(initialScenario: launchScenario)
        }
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var scenario: AppLaunchScenario?
    @State private var selectedTab: Int
    @State private var healthStore: HealthStore

    init(
        initialScenario: AppLaunchScenario?,
        healthStore: HealthStore? = nil
    ) {
        _scenario = State(initialValue: initialScenario)
        _selectedTab = State(initialValue: initialScenario?.isHealthTab == true ? 1 : 0)
        let resolvedStore = healthStore ?? HealthStore.makeForLaunch(scenario: initialScenario)
        _healthStore = State(initialValue: resolvedStore)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(scenario: $scenario)
                .tabItem {
                    Label("Dashboard", systemImage: "gauge")
                }
                .tag(0)

            HealthView(store: healthStore)
                .tabItem {
                    Label("Health", systemImage: "heart.fill")
                        .accessibilityIdentifier(AccessibilityID.healthTab)
                }
                .tag(1)
        }
        .task {
            await hydrateOnLaunch()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await healthStore.loadOnAppear() }
            }
        }
    }

    func hydrateOnLaunch() async {
        await healthStore.loadOnAppear()
    }
}

private struct DashboardView: View {
    @Binding var scenario: AppLaunchScenario?
    @State private var hasCheckedInToday = false

    private var activeScenario: AppLaunchScenario {
        scenario ?? .empty
    }

    private var scores: CoachPillarScores {
        PillarScoringEngine().score(window: activeScenario.initialSnapshots)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Bio-Coach")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(AccessibilityID.rootTitle)
                Text("Overall Score: \(scores.overall)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.overallScore)
                if let banner = activeScenario.bannerMessage {
                    Text(banner)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier(AccessibilityID.statusBanner)
                }
                actionControls
            }
            .padding()
        }
    }

    @ViewBuilder
    private var actionControls: some View {
        if activeScenario == .error {
            Button("Retry Sync") {
                hasCheckedInToday = false
                scenario = .populated
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.retryButton)
        } else if hasCheckedInToday {
            Text("Checked in today")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button("Undo Check-In") {
                hasCheckedInToday = false
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.undoLogButton)
        } else {
            Button("Quick Check-In") {
                hasCheckedInToday = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.quickLogButton)
        }
    }
}
