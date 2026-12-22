import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("FAC-53 nutrition target flex")
struct NutritionTargetFlexTests {
    private let monday = Date(timeIntervalSince1970: 1_736_121_600)

    @Test("AC-1 preserves a completed target and flexes only remaining days")
    func flexesProspectiveDaysWithinApprovedBounds() throws {
        let agreement = try agreement(minimumCalories: 1800, maximumCalories: 2200)
        let completed = snapshot(day: monday, calories: 2500, targetCalories: 2000)
        let result = NutritionTargetFlexPlanner.allocate(
            agreement: agreement,
            snapshots: [completed],
            reviewedDayIDs: [],
            today: monday.addingTimeInterval(86400),
            calendar: utc
        )

        #expect(result.targets[completed.id]?.caloriesKcal == 2000)
        #expect(result.targets[dayID(1)]?.caloriesKcal == 1917)
        #expect(result.explanations[dayID(1)]?.contains("weekly target") == true)
        #expect(result.unallocatedCaloriesKcal == 0)
    }

    @Test("AC-1 keeps the unresolved difference visible when bounds prevent balancing")
    func retainsUnallocatedDifference() throws {
        let agreement = try agreement(minimumCalories: 1900, maximumCalories: 2200)
        let completed = snapshot(day: monday, calories: 3000, targetCalories: 2000)
        let result = NutritionTargetFlexPlanner.allocate(
            agreement: agreement,
            snapshots: [completed],
            reviewedDayIDs: [],
            today: monday.addingTimeInterval(86400),
            calendar: utc
        )

        #expect(result.targets[dayID(1)]?.caloriesKcal == 1900)
        #expect(result.unallocatedCaloriesKcal == -400)
    }

    @Test("AC-1 late evidence revisions update future flex without rewriting history")
    func lateEvidenceRevisionReallocatesFutureOnly() throws {
        let agreement = try agreement(minimumCalories: 1800, maximumCalories: 3000)
        let original = snapshot(day: monday, calories: 2500, targetCalories: 2000)
        let revised = snapshot(day: monday, calories: 2000, targetCalories: 2500)
        let lockedTarget = NutritionDailyTarget(caloriesKcal: 2000, proteinGrams: 150)
        let today = monday.addingTimeInterval(2 * 86400)

        let before = NutritionTargetFlexPlanner.allocate(
            agreement: agreement,
            snapshots: [original],
            reviewedDayIDs: [original.id],
            lockedTargets: [original.id: lockedTarget],
            today: today,
            calendar: utc
        )
        let after = NutritionTargetFlexPlanner.allocate(
            agreement: agreement,
            snapshots: [revised],
            reviewedDayIDs: [revised.id],
            lockedTargets: [revised.id: lockedTarget],
            today: today,
            calendar: utc
        )

        #expect(before.targets[original.id]?.caloriesKcal == 2000)
        #expect(after.targets[revised.id]?.caloriesKcal == 2000)
        #expect((after.targets[dayID(2)]?.caloriesKcal ?? 0) > (before.targets[dayID(2)]?.caloriesKcal ?? 0))
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func dayID(_ offset: Int) -> String {
        DailyHealthSnapshot.dayIdentifier(
            for: monday.addingTimeInterval(Double(offset) * 86400),
            calendar: utc
        )
    }

    private func agreement(minimumCalories: Int, maximumCalories: Int) throws -> NutritionTargetAgreement {
        try NutritionTargetAgreement(
            weekStart: monday,
            weeklyCaloriesKcal: 14000,
            weeklyProteinGrams: 1050,
            minimumDailyTarget: NutritionDailyTarget(caloriesKcal: minimumCalories, proteinGrams: 130),
            maximumDailyTarget: NutritionDailyTarget(caloriesKcal: maximumCalories, proteinGrams: 170)
        )
    }

    private func snapshot(day: Date, calories: Int, targetCalories: Int) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: utc),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: calories,
                proteinGrams: 150,
                carbsGrams: 200,
                fatGrams: 60,
                targetCaloriesKcal: targetCalories,
                targetProteinGrams: 150
            )
        )
    }
}
