import Foundation
import SpindleAnalytics
import SpindleDomain

extension HealthStore {
    var currentDayStart: Date {
        calendar.startOfDay(for: now())
    }

    var currentDayId: String {
        DailyHealthSnapshot.dayIdentifier(for: currentDayStart, calendar: calendar)
    }

    var todayManualRecord: DailyHealthSnapshot? {
        manualByDayId[currentDayId]
    }

    var nutritionFlex: NutritionDailyTargetFlexAllocation? {
        guard let nutritionAgreement else { return nil }
        return NutritionTargetFlexPlanner.allocate(
            agreement: nutritionAgreement,
            snapshots: snapshots,
            today: now(),
            calendar: calendar
        )
    }

    var baseNutritionTarget: NutritionDailyTarget {
        configuredNutritionTarget ?? .standard
    }

    var configuredNutritionTarget: NutritionDailyTarget? {
        if let nutritionDailyGoals {
            return nutritionDailyGoals
        }
        guard
            let previous = csvSnapshots.last(where: { $0.id == currentDayId })?.nutrition,
            previous.hasImportedTargets == true
        else {
            return nil
        }
        return NutritionDailyTarget(
            caloriesKcal: previous.targetCaloriesKcal,
            proteinGrams: previous.targetProteinGrams
        )
    }

    var todayNutritionTarget: NutritionDailyTarget? {
        guard let weekly = nutritionFlex?.targets[currentDayId] else {
            return configuredNutritionTarget
        }
        return NutritionDailyTarget(
            caloriesKcal: weekly.caloriesKcal,
            proteinGrams: weekly.proteinGrams,
            carbsGrams: nutritionDailyGoals?.carbsGrams,
            fatGrams: nutritionDailyGoals?.fatGrams
        )
    }

    var isShowingRetryBanner: Bool {
        bannerMessage == Self.appleHealthFailed
    }
}
