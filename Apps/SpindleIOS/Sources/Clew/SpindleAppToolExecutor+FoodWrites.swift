import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func cookDish(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        let parts = try await foodItems(call.arguments["ingredients"], eatenAt: health.now())
        guard parts.allSatisfy({ $0.food.unit != .servings }) else {
            throw ClewFood.Problem(message: "Give every ingredient in g or ml.")
        }
        let weight = call.arguments["cooked_weight_g"]?.doubleValue ?? 0
        let dish: Food
        do {
            dish = try Food(
                cooking: call.arguments["name"]?.stringValue ?? "",
                from: parts.map(\.entry),
                cookedWeightGrams: weight
            )
        } catch {
            throw ClewFood
                .Problem(message: "A dish needs a name and a cooked weight that fits its ingredients.")
        }
        if
            call.arguments["weight_confirmed"]?.boolValue != true,
            let doubt = FoodDishDraft.doubt(cookedWeight: weight, from: parts.map(\.entry))
        {
            throw ClewFood.Problem(
                message: "\(doubt) Add what is missing, such as water, or ask the user to confirm the weight."
            )
        }
        let change = try await health.save(dish)
        return foodChanged(
            call,
            title: "Saved a dish",
            detail: dish.name,
            undo: change,
            output: ["dish": ClewFood.record(of: dish)]
        )
    }

    func changeFoodEntry(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        guard
            let id = call.arguments["entry_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let old = health.foodEntries.first(where: { $0.id == id })
        else { throw ClewFood.Problem(message: "No entry has that ID. Read get_food_log first.") }
        if try ClewFood.isDeletion(call.arguments["delete"]) {
            let change = try await health.deleteFoodEntry(id: id)
            return foodChanged(call, title: "Deleted food", detail: old.foodName, undo: change, output: [:])
        }
        let sent = call.arguments["eaten_at"] ?? .null
        let time = sent == .null
            ? nil : try ClewFood.time(sent, now: health.now(), calendar: health.calendar)
        let new = try ClewFood.correct(old, amount: call.arguments["amount"], loggedAt: time)
        let change = try await health.log([new])
        let output = ["entry": ClewFood.record(of: new, timeZone: health.calendar.timeZone)]
        return foodChanged(
            call, title: "Corrected food", detail: old.foodName, undo: change, output: output
        )
    }
}
