import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func cookDish(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        let parts = try await foodItems(call.arguments["ingredients"], eatenAt: health.now())
        guard parts.allSatisfy({ $0.food.unit != .servings }) else {
            throw ClewFood.Problem(message: "Give every ingredient in g or ml.")
        }
        let dish: Food
        do {
            dish = try Food(
                cooking: call.arguments["name"]?.stringValue ?? "",
                from: parts.map(\.entry),
                cookedWeightGrams: call.arguments["cooked_weight_g"]?.doubleValue ?? 0
            )
        } catch {
            throw ClewFood
                .Problem(message: "A dish needs a name and a cooked weight that fits its ingredients.")
        }
        try await health.save(dish)
        return foodChanged(
            call,
            title: "Saved a dish",
            detail: dish.name,
            undo: FoodLogUndo(remove: [], restore: [], forget: [dish.id]),
            output: ["dish": ClewFood.record(of: dish)]
        )
    }

    func changeFoodEntry(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        guard
            let id = call.arguments["entry_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let old = health.foodEntries.first(where: { $0.id == id })
        else { throw ClewFood.Problem(message: "No entry has that ID. Read get_food_log first.") }
        let undo = FoodLogUndo(remove: [], restore: [old], forget: [])
        if call.arguments["delete"]?.boolValue == true {
            try await health.deleteFoodEntry(id: id)
            return foodChanged(call, title: "Deleted food", detail: old.foodName, undo: undo, output: [:])
        }
        let time = try call.arguments["eaten_at"]?.stringValue.map {
            try ClewFood.time($0, now: health.now(), calendar: health.calendar)
        }
        let new: FoodEntry
        do {
            new = try old.changing(
                amount: call.arguments["amount"]?.doubleValue ?? old.amount, loggedAt: time ?? old.loggedAt
            )
        } catch {
            throw ClewFood.Problem(message: "The amount must be above 0.")
        }
        try await health.log(new)
        let output = ["entry": ClewFood.record(of: new, timeZone: health.calendar.timeZone)]
        return foodChanged(call, title: "Corrected food", detail: old.foodName, undo: undo, output: output)
    }
}
