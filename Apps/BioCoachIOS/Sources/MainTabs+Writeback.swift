import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension MainTabsView {
    var canWriteAppleHealth: Bool {
        scenario == nil && writesLocalRecords && scenePhase == .active
            && health.sourceConnections.shouldFetchAppleHealth && health.hasLoadedInitialData
    }

    var writebackTrigger: WritebackTrigger {
        .init(
            enabled: canWriteAppleHealth,
            workouts: trainingStore.state.history,
            wellness: wellness.snapshot,
            measurements: measurements.snapshot,
            conditioningRevision: conditioningRevision
        )
    }

    struct WritebackTrigger: Equatable {
        let enabled: Bool
        let workouts: [WorkoutSession]
        let wellness: WellnessRoutineSnapshot
        let measurements: MeasurementCheckInSnapshot
        let conditioningRevision: Int
    }

    func reconcileAppleHealthExports() async {
        guard
            let source = health.dataSource as? AppleHealthKitDataSource,
            canWriteAppleHealth else { return }
        if await !writeback.reconcile(
            source: source,
            wellness: wellness.repository,
            measurements: measurements.repository,
            isEnabled: { canWriteAppleHealth }
        ) {
            health.bannerMessage = "Bio-Coach will retry logs that could not sync to Apple Health."
        }
    }
}
