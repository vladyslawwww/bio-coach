import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

enum AccessibilityID {
    static let rootTitle = "biocoach.root.title"
    static let overallScore = "biocoach.root.overallScore"
    static let statusBanner = "biocoach.root.statusBanner"
    static let quickLogButton = "biocoach.root.quickLogButton"
    static let undoLogButton = "biocoach.root.undoLogButton"
    static let calendarLink = "biocoach.root.calendarLink"
    static let retryButton = "biocoach.root.retryButton"
}

@main
struct BioCoachIOSApp: App {
    private let launchScenario = AppLaunchScenario.current()

    var body: some Scene {
        WindowGroup {
            if launchScenario == .calendarPlan || launchScenario == .calendarOffline {
                NavigationStack {
                    CalendarPlanView(persists: false, startsOffline: launchScenario == .calendarOffline)
                }
            } else {
                ContentView(initialScenario: launchScenario)
            }
        }
    }
}

private struct ContentView: View {
    @State private var scenario: AppLaunchScenario
    @State private var hasCheckedInToday = false

    init(initialScenario: AppLaunchScenario) {
        _scenario = State(initialValue: initialScenario)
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
                NavigationLink("Plan an Activity") { CalendarPlanView() }
                    .accessibilityIdentifier(AccessibilityID.calendarLink)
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
