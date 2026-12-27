import BioCoachAnalytics
import BioCoachDomain

extension DashboardView {
    var scores: CoachPillarScores? {
        snapshots.isEmpty ? nil : PillarScoringEngine().score(window: snapshots)
    }
}
