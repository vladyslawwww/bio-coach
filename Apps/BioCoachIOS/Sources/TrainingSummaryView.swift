import BioCoachDomain
import SwiftUI

/// Next-session recommendation, override controls, and workout history for the training screen.
struct TrainingSummaryView: View {
    @ObservedObject var store: TrainingSessionStore
    @State var equipmentOverride: TrainingEquipment?
    @State var availableMinutes = 30

    var body: some View {
        TrainingConcernSection(store: store)
        if !hasBlockingConcernDecision {
            if !store.state.isOverriding {
                coverageSection
            }
            if store.state.isOverriding {
                overrideSection
            } else if let recommendation = store.state.recommendation {
                recommendationSection(recommendation)
            }
        }
        TrainingHistoryView(store: store)
    }

    private var hasBlockingConcernDecision: Bool {
        store.state.pendingConcern != nil
            || store.state.concernDecision == .pause
            || store.state.concernDecision == .skip
    }
}
