import ActivityKit
import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension RoutineActivityAttributes.ContentState {
    init(_ evaluation: DailyRoutineEvaluation, slot: RoutineSlot) {
        self.init(
            completed: evaluation.items(for: slot).count(where: \.status.isDoneOrSkipped),
            pendingIDs: evaluation.dueItems(for: slot).map(\.id)
        )
    }
}

/// Keeps a running routine Live Activity current, whichever screen or Coach tool changed the routine.
@MainActor
enum RoutineActivitySync {
    static func update(from evaluation: DailyRoutineEvaluation, now: Date) async {
        for activity in Activity<RoutineActivityAttributes>.activities {
            guard let slot = RoutineSlot.allCases.first(where: { $0.title == activity.attributes.slot })
            else { continue }
            let state = RoutineActivityAttributes.ContentState(evaluation, slot: slot)
            let staleDate = activity.content.staleDate
            if state.remaining == 0 || (staleDate ?? .distantFuture) <= now {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else if state != activity.content.state {
                await activity.update(.init(state: state, staleDate: staleDate))
            }
        }
    }
}
