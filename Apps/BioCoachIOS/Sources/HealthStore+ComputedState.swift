import BioCoachAnalytics
import BioCoachDomain
import Foundation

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
            reviewedDayIDs: reviewedNutritionDayIDs,
            lockedTargets: lockedNutritionTargets,
            today: now(),
            calendar: calendar
        )
    }

    var todayNutritionTarget: NutritionDailyTarget? {
        nutritionFlex?.targets[currentDayId]
    }

    var todayNutritionExplanation: String? {
        guard let allocation = nutritionFlex else { return nil }
        let remainder = allocation.unallocatedCaloriesKcal
        let proteinRemainder = allocation.unallocatedProteinGrams
        guard remainder != 0 || abs(proteinRemainder) > 0.01 else {
            return allocation.explanations[currentDayId]
        }
        return "Within your approved daily bounds, \(abs(remainder)) kcal and " +
            "\(Int(abs(proteinRemainder).rounded())) g protein remain unallocated this week."
    }

    var hasSavedManualCheckIn: Bool {
        todayManualRecord != nil
    }

    var isShowingRetryBanner: Bool {
        bannerMessage?.contains("Retry") == true
    }
}
