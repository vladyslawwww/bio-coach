import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func buildWellnessHealthJSON() -> BYOKJSONValue {
        let iso = ISO8601DateFormatter()
        let takenIDs = wellness.todayTakenSupplementIDs()
        let stack = wellness.snapshot.allSupplements.map { item in
            BYOKJSONValue.object([
                "id": .string(item.id.uuidString),
                "name": .string(item.name),
                "brand": item.productLabel?.brand.map(BYOKJSONValue.string) ?? .null,
                "ingredients": .array((item.productLabel?.ingredients ?? []).map(BYOKJSONValue.string)),
                "dose": .string("\(item.amount) \(item.unit)"),
                "timing": .string(item.timingSlot.rawValue),
                "taken_today": .bool(takenIDs.contains(item.id)),
            ])
        }
        let caffeineLogs = wellness.todayCaffeineLogs().map { log in
            BYOKJSONValue.object([
                "id": .string(log.id.uuidString),
                "mg": .number(Double(log.milligrams)),
                "source": .string(log.displaySourceName),
                "serving_ml": log.servingMillilitres.map { .number(Double($0)) } ?? .null,
                "logged_at": .string(iso.string(from: log.loggedAt)),
            ])
        }
        let policy = wellness.snapshot.effectiveCaffeinePolicy
        return .object([
            "water_bottle_ml": .number(Double(wellness.todayBottleSizeMl)),
            "water_daily_bottle_goal": .number(Double(wellness.todayBottleGoal)),
            "water_today_effective_ml": .number(Double(wellness.todayEffectiveWaterMl())),
            "water_today_bottles": .number(wellness.todayBottlesCompleted()),
            "supplement_stack": .array(stack),
            "caffeine_today_mg": .number(Double(wellness.todayCaffeineMg())),
            "caffeine_daily_limit_mg": .number(Double(policy.dailyLimitMg)),
            "caffeine_cutoff_hour": .number(Double(policy.cutoffMinuteOfDay) / 60),
            "caffeine_estimated_bedtime_mg": .number(Double(wellness.estimatedBedtimeCaffeineMg())),
            "caffeine_today_logs": .array(caffeineLogs),
        ])
    }
}
