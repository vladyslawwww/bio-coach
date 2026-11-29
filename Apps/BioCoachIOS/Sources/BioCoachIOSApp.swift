import BioCoachAnalytics
import BioCoachCoach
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
                DashboardContentView(initialScenario: launchScenario)
            }
        }
    }
}
