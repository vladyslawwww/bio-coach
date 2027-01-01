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
        nutritionDailyGoals ?? .standard
    }

    var todayNutritionTarget: NutritionDailyTarget? {
        guard let weekly = nutritionFlex?.targets[currentDayId] else {
            return nutritionDailyGoals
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
