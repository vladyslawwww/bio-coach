import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

enum AccessibilityID {
    static let rootTitle = "biocoach.root.title"
    static let overallScore = "biocoach.root.overallScore"
    static let statusBanner = "biocoach.root.statusBanner"
    static let quickLogButton = "biocoach.root.quickLogButton"
    static let undoLogButton = "biocoach.root.undoLogButton"
    static let physique = "biocoach.root.physique"
    static let longevity = "biocoach.root.longevity"
    static let strength = "biocoach.root.strength"
    static let consistency = "biocoach.root.consistency"
    static let readiness = "biocoach.root.readiness"
    static let inspectButton = "biocoach.root.inspectButton"
    static let insightsSampleLabel = "biocoach.root.insightsSampleLabel"
    static let insightsTitle = "biocoach.root.insightsTitle"
    static let closeInsightsButton = "biocoach.root.closeInsightsButton"
    static let coachButton = "biocoach.root.coachButton"
    static let coachAction = "biocoach.root.coachAction"
    static let coachExplainButton = "biocoach.root.coachExplainButton"
    static let coachModelStatus = "biocoach.root.coachModelStatus"
    static let closeCoachButton = "biocoach.root.closeCoachButton"
    static let openAISettings = "biocoach.coach.openAISettings"
    static let openAIKey = "biocoach.coach.openAIKey"
    static let saveOpenAIKey = "biocoach.coach.saveOpenAIKey"
    static let removeOpenAIKey = "biocoach.coach.removeOpenAIKey"
    static let sendOpenAIRequest = "biocoach.coach.sendOpenAIRequest"
    static let openAIStatus = "biocoach.coach.openAIStatus"
    static let macBridgeSettings = "biocoach.coach.macBridgeSettings"
    static let macBridgeEndpoint = "biocoach.coach.macBridgeEndpoint"
    static let macBridgeToken = "biocoach.coach.macBridgeToken"
    static let saveMacBridgePairing = "biocoach.coach.saveMacBridgePairing"
    static let removeMacBridgePairing = "biocoach.coach.removeMacBridgePairing"
    static let sendMacBridgeRequest = "biocoach.coach.sendMacBridgeRequest"
    static let macBridgeStatus = "biocoach.coach.macBridgeStatus"
    static let macBridgeSuggestion = "biocoach.coach.macBridgeSuggestion"
    static let retryButton = "biocoach.root.retryButton"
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
    @State private var hasCheckedInToday = false
    @State private var activeSheet: DashboardSheet?

    private enum DashboardSheet: String, Identifiable {
        case insights
        case coach

        var id: Self {
            self
        }
    }

    init(initialScenario: AppLaunchScenario) {
        _scenario = State(initialValue: initialScenario)
    }

    private var snapshots: [DailyHealthSnapshot] {
        scenario.initialSnapshots
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Bio-Coach")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier(AccessibilityID.rootTitle)
                    if let banner = scenario.bannerMessage {
                        Text(banner)
                            .font(.callout)
                            .padding(12)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier(AccessibilityID.statusBanner)
                    }
                    actionControls
                    Button("Daily Coach") { activeSheet = .coach }
                        .accessibilityIdentifier(AccessibilityID.coachButton)
                    if let scores {
                        Text("Sample data")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        scoreSummary(scores)
                    } else {
                        Text("No health and training history yet")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.overallScore)
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .insights:
                    insights
                case .coach:
                    DailyCoachView(store: scenario.dailyCoachStore(
                        scores: scores,
                        finding: finding
                    ))
                }
            }
        }
    }

    private func scoreSummary(_ scores: CoachPillarScores) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Overall Score: \(scores.overall)")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.overallScore)
            scoreGauge("Physique", value: scores.physique)
                .accessibilityIdentifier(AccessibilityID.physique)
            scoreGauge("Longevity", value: scores.longevity)
                .accessibilityIdentifier(AccessibilityID.longevity)
            scoreGauge("Strength", value: scores.strength)
                .accessibilityIdentifier(AccessibilityID.strength)
            scoreGauge("Consistency", value: scores.consistency)
                .accessibilityIdentifier(AccessibilityID.consistency)
            scoreGauge("Readiness & Mind", value: scores.readiness)
                .accessibilityIdentifier(AccessibilityID.readiness)
            Button("Inspect Data") { activeSheet = .insights }
                .accessibilityIdentifier(AccessibilityID.inspectButton)
        }
        .padding()
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
    }

    private func scoreGauge(_ title: LocalizedStringKey, value: Int) -> some View {
        Gauge(value: Double(value), in: 0 ... 100) {
            Text(title)
        } currentValueLabel: {
            Text(value, format: .number)
        }
        .gaugeStyle(.accessoryLinearCapacity)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scores: CoachPillarScores? {
        snapshots.isEmpty ? nil : PillarScoringEngine().score(window: snapshots)
    }

    private var finding: CorrelationFinding? {
        CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots)
    }

    private var insights: some View {
        NavigationStack {
            List {
                Section("Observed Patterns") {
                    Text("Sample data")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(AccessibilityID.insightsSampleLabel)
                    if let finding {
                        Text(finding.triggerSummary)
                            .font(.headline)
                        Text(finding.outcomeSummary)
                        Text(
                            "Based on \(finding.sampleSize) day pairs. Other factors may explain the pattern."
                        )
                        .foregroundStyle(.secondary)
                    } else {
                        Text("No pattern found in the available history.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                Text("Insights")
                    .font(.headline)
                    .accessibilityIdentifier(AccessibilityID.insightsTitle)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { activeSheet = nil }
                        .accessibilityIdentifier(AccessibilityID.closeInsightsButton)
                }
            }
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
