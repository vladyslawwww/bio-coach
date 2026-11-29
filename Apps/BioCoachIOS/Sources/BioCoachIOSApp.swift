import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

enum AccessibilityID {
    // Root Dashboard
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

private struct ContentView: View {
    @State private var scenario: AppLaunchScenario
    @State private var selectedTab: Int

    init(initialScenario: AppLaunchScenario) {
        _scenario = State(initialValue: initialScenario)
        _selectedTab = State(initialValue: initialScenario.isHealthTab ? 1 : 0)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(scenario: $scenario)
                .tabItem {
                    Label("Dashboard", systemImage: "gauge")
                }
                .tag(0)

            HealthView(scenario: scenario)
                .tabItem {
                    Label("Health", systemImage: "heart.fill")
                }
                .tag(1)
        }
    }
}

private struct DashboardView: View {
    @Binding var scenario: AppLaunchScenario
    @State private var hasCheckedInToday = false

    private var scores: CoachPillarScores {
        PillarScoringEngine().score(window: scenario.initialSnapshots)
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
                if let banner = scenario.bannerMessage {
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
        if scenario == .error {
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
