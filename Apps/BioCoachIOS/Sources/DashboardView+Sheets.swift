import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

extension DashboardView {
    @ViewBuilder
    func sheetContent(_ sheet: DashboardSheet) -> some View {
        switch sheet {
        case .insights:
            DashboardInsightsView(
                showsSampleData: scenario != .empty,
                findings: findings,
                snapshots: snapshots,
                plans: activityPlans,
                strengthScore: scores?.strength ?? 0,
                selectedPillar: selectedPillar,
                scores: scores
            )
        case .coach:
            DailyCoachView(
                brief: OfflineDailyCoach().brief(
                    scores: scores,
                    finding: findings.first,
                    sleep: snapshots.compactMap(\.sleep).last
                ),
                request: scores.map {
                    CoachingBriefRequest(
                        scores: $0,
                        findings: findings,
                        gymROI: nil,
                        userGoalNote: ""
                    )
                },
                showsSampleData: scenario != .empty,
                wellnessStore: wellnessStore,
                starterReview: starterWeek?.nextSession.map {
                    StarterWeekReviewContext(store: trainingStore, starter: $0.recommendation)
                },
                preferenceRepository: scenario.isReleaseProof
                    ? CoachPreferenceRepository(file: nil)
                    : .local
            )
        case .wellness:
            WellnessRoutineView(store: wellnessStore)
        }
    }
}
