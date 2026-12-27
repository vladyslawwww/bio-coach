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
    @State var selectedPillar: BioPillar?
    @State var lowEnergyQuestionAnswered = false
    @State var weeklyReviewExpanded = false
    @State var coachingExpanded = false
    @State var planChangesExpanded = false
    @State var weeklyReviewTracker = WeeklyReviewAmendmentTracker()
    @AppStorage("biocoach.weeklyReview.updatedID") var persistedWeeklyReviewUpdatedID = ""
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @EnvironmentObject var trialController: CoachingTrialController

    enum DashboardSheet: String, Identifiable {
        case insights
        case coach
        case wellness

        var id: Self {
            self
        }
    }

    var isWeeklyReviewAmended: Bool {
        let reviewID = WeeklyReviewAmendmentTracker.reviewID(
            for: snapshots,
            calendar: .current
        )
        return weeklyReviewTracker.isAmended(
            reviewID: reviewID,
            persistedUpdatedReviewID: persistedWeeklyReviewUpdatedID
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                dashboardContent
            }
            .bioCanvasBackground()
            .sheet(item: $activeSheet, content: sheetContent)
            .task { await wellnessStore.refresh() }
            .onAppear {
                weeklyReviewTracker.syncBaseline(
                    snapshots: snapshots,
                    plans: activityPlans
                )
            }
            .onChange(of: snapshots) { _, updated in
                let amended = weeklyReviewTracker.handleUpdatedSnapshots(
                    updated,
                    plans: activityPlans,
                    persistedUpdatedReviewID: &persistedWeeklyReviewUpdatedID
                )
                if amended {
                    weeklyReviewExpanded = true
                }
            }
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
