import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct DashboardView: View {
    @Binding var scenario: AppLaunchScenario
    @Binding var selectedTab: Int
    let snapshots: [DailyHealthSnapshot]
    let starterWeek: StarterWeek?
    let trainingStore: TrainingSessionStore
    let activityPlans: [PlannedActivityBlock]
    let todayPlans: [PlannedActivityBlock]
    let planChanges: [ActivityPlanChange]
    var activityMatches: [ActivityMatch] = []
    let canUndoPlanChange: Bool
    let onUndoPlanChange: (ActivityPlanChange) -> Void
    let wellnessStore: WellnessRoutineStore
    let recoveryActions: RecoveryReminderActionsPresentation
    let hasSavedCheckIn: Bool
    let onQuickCheckIn: () -> Void

    @State var activeSheet: DashboardSheet?
    @State var lowEnergyQuestionAnswered = false
    @State var weeklyReviewExpanded = false
    @State var coachingExpanded = false
    @State var planChangesExpanded = false
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
    @EnvironmentObject var trialController: CoachingTrialController

    enum DashboardSheet: String, Identifiable {
        case insights
        case coach
        case wellness

        var id: Self {
            self
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                dashboardContent
            }
            .sheet(item: $activeSheet, content: sheetContent)
            .task { await wellnessStore.refresh() }
        }
    }
}

extension PlannedActivityKind {
    var dashboardTitle: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        case .custom: "Custom commitment"
        }
    }
}
