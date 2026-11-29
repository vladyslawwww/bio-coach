import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

private enum AppRootTab: Hashable {
    case dashboard
    case calendar
}

@main
struct BioCoachIOSApp: App {
    private let explicitScenario = AppLaunchScenario.explicitScenario()
    private let launchScenario = AppLaunchScenario.current()

    var body: some Scene {
        WindowGroup {
            RootTabView(
                explicitScenario: explicitScenario,
                launchScenario: launchScenario
            )
        }
    }
}

private struct RootTabView: View {
    @State private var selectedTab: AppRootTab
    @State private var calendarViewModel: CalendarPlanViewModel
    private let launchScenario: AppLaunchScenario

    init(explicitScenario: AppLaunchScenario?, launchScenario: AppLaunchScenario) {
        self.launchScenario = launchScenario
        _selectedTab = State(initialValue: launchScenario.isCalendarScenario ? .calendar : .dashboard)
        _calendarViewModel = State(
            initialValue: CalendarPlanDependenciesFactory.makeViewModel(explicitScenario: explicitScenario)
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ContentView(
                initialScenario: launchScenario,
                onOpenCalendar: { selectedTab = .calendar }
            )
            .tabItem {
                Label("Today", systemImage: "heart.text.square")
            }
            .tag(AppRootTab.dashboard)

            CalendarPlanView(viewModel: calendarViewModel)
                .tabItem {
                    Label("Plan", systemImage: "calendar.badge.clock")
                }
                .tag(AppRootTab.calendar)
        }
    }
}

private struct ContentView: View {
    @State private var scenario: AppLaunchScenario
    @State private var hasCheckedInToday = false
    private let onOpenCalendar: () -> Void

    init(initialScenario: AppLaunchScenario, onOpenCalendar: @escaping () -> Void) {
        _scenario = State(initialValue: initialScenario)
        self.onOpenCalendar = onOpenCalendar
    }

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
                Button("Plan Gym & Walk") {
                    onOpenCalendar()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.openCalendarButton)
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
