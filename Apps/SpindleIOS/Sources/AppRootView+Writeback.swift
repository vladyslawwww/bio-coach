import SpindleAnalytics
import SpindleClew
import SpindleDomain
import SpindlePersistence
import SpindleSync
import SwiftUI

extension AppRootView {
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
            food: health.foodEntries,
            conditioningRevision: conditioningRevision
        )
    }

    struct WritebackTrigger: Equatable {
        let enabled: Bool
        let workouts: [WorkoutSession]
        let wellness: WellnessRoutineSnapshot
        let measurements: MeasurementCheckInSnapshot
        let food: [FoodEntry]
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
            food: health.foodRepository,
            isEnabled: { canWriteAppleHealth }
        ) {
            health.bannerMessage = "Spindle will retry logs that could not sync to Apple Health."
        }
    }
}
