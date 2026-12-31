import BioCoachDomain
import BioCoachSync

extension HealthStore {
    func rebuildSnapshots() {
        let combined = Array(importedByDayId.values) + Array(manualByDayId.values)
        snapshots = HealthSnapshotMerger().merge(
            combined + Array(fitatuHealthKitByDayId.values) + csvSnapshots,
            excludingWorkoutIDs: deletedWorkoutIDs,
            excludingAppleHealthWorkouts: !hasLoadedWorkoutDeletionTombstones
        )
        let today = currentDayId
        if let index = snapshots.firstIndex(where: { $0.id == today }) {
            if let record = snapshots[index].nutrition, let target = activeNutritionOverride {
                snapshots[index] = snapshots[index].replacingNutrition(DailyNutrition(
                    caloriesKcal: record.caloriesKcal,
                    proteinGrams: record.proteinGrams,
                    carbsGrams: record.carbsGrams,
                    fatGrams: record.fatGrams,
                    targetCaloriesKcal: target.caloriesKcal,
                    targetProteinGrams: target.proteinGrams,
                    source: record.source,
                    reportedFields: record.reportedFields,
                    isPartialDay: record.isPartialDay,
                    hasImportedTargets: record.hasImportedTargets
                ))
            }
            todaySnapshot = snapshots[index]
        } else {
            todaySnapshot = nil
        }
    }

    private var activeNutritionOverride: NutritionDailyTarget? {
        nutritionFlex?.targets[currentDayId] ?? nutritionDailyGoals
    }

    func syncDraftFromPersistedManual() {
        draft = HealthCheckInDraft(from: todayManualRecord)
    }
}
