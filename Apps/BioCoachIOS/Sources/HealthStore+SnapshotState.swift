import BioCoachSync

extension HealthStore {
    func rebuildSnapshots() {
        let combined = Array(importedByDayId.values) + Array(manualByDayId.values)
        snapshots = HealthSnapshotMerger().merge(
            combined + Array(fitatuHealthKitByDayId.values) + csvSnapshots,
            excludingWorkoutIDs: deletedWorkoutIDs,
            excludingAppleHealthWorkouts: !hasLoadedWorkoutDeletionTombstones
        )
        todaySnapshot = snapshots.first { $0.id == currentDayId }
    }

    func syncDraftFromPersistedManual() {
        draft = HealthCheckInDraft(from: todayManualRecord)
    }
}
