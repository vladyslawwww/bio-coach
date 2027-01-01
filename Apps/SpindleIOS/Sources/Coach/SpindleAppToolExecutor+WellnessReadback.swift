import Foundation
import SpindleAnalytics
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
    /// Set only when the habit is steady and differs from the plan, so Coach can offer to move the plan.
    private func usualTime(_ item: SupplementSchedule) -> BYOKJSONValue {
        wellness.snapshot.usualMinute(for: item, asOf: health.now(), calendar: health.calendar)
            .map { .string(String(format: "%02d:%02d", $0 / 60, $0 % 60)) } ?? .null
    }

    func buildWellnessHealthJSON() -> BYOKJSONValue {
        let iso = ISO8601DateFormatter()
        let takenIDs = wellness.takenSupplementIDs()
        let stack = wellness.snapshot.supplements.map { item in
            BYOKJSONValue.object([
                "id": .string(item.id.uuidString),
                "name": .string(item.name),
                "brand": item.productLabel?.brand.map(BYOKJSONValue.string) ?? .null,
                "ingredients": .array((item.productLabel?.ingredients ?? []).map(BYOKJSONValue.string)),
                "dose": .string("\(item.amount) \(item.unit)"),
                "timing": .string(item.timingSlot.rawValue),
                "usually_taken_at": usualTime(item),
                "taken_today": .bool(takenIDs.contains(item.id)),
            ])
        }
        let caffeineLogs = wellness.caffeineLogs().map { log in
            BYOKJSONValue.object([
                "id": .string(log.id.uuidString),
                "mg": .number(Double(log.milligrams)),
                "source": .string(log.displaySourceName),
                "serving_ml": log.servingMillilitres.map { .number(Double($0)) } ?? .null,
                "logged_at": .string(iso.string(from: log.loggedAt)),
            ])
        }
        let policy = wellness.snapshot.caffeinePolicy
        return .object([
            "water_bottle_ml": .number(Double(wellness.snapshot.waterRoutine.bottleAmountMillilitres)),
            "water_daily_bottle_goal": .number(Double(wellness.snapshot.waterRoutine.dailyBottleGoal)),
            "water_today_effective_ml": .number(Double(wellness.effectiveWaterMl())),
            "water_today_bottles": .number(wellness.bottlesCompleted()),
            "supplement_stack": .array(stack),
            "caffeine_today_mg": .number(Double(wellness.caffeineMg())),
            "caffeine_daily_limit_mg": .number(Double(policy.dailyLimitMg)),
            "caffeine_cutoff_hour": .number(Double(policy.cutoffMinuteOfDay) / 60),
            "caffeine_estimated_bedtime_mg": .number(Double(wellness.estimatedBedtimeCaffeineMg())),
            "caffeine_today_logs": .array(caffeineLogs),
        ])
    }
}
