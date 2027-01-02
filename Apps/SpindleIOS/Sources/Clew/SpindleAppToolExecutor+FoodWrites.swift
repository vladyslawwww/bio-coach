import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func cookDish(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        let existingID = try existingDishID(call.arguments["food_id"])
        let parts = try await foodItems(call.arguments["ingredients"], eatenAt: health.now())
        guard parts.allSatisfy({ $0.food.unit != .servings }) else {
            throw ClewFood.Problem(message: "Give every ingredient in g or ml.")
        }
        let weight = call.arguments["cooked_weight_g"]?.doubleValue ?? 0
        let dish: Food
        do {
            dish = try Food(
                id: existingID ?? UUID(),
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
                message: "\(doubt) Ask the user. Send weight_confirmed only if they say it is right."
            )
        }
        let change = try await health.save(dish)
        return foodChanged(
            call,
            title: existingID == nil ? "Saved a dish" : "Updated a dish",
            detail: dish.name,
            undo: change,
            output: ["dish": ClewFood.record(of: dish)]
        )
    }

    private func existingDishID(_ rawID: BYOKJSONValue?) throws -> UUID? {
        guard let rawID, rawID != .null else { return nil }
        guard
            let id = rawID.stringValue.flatMap(UUID.init(uuidString:)),
            let existing = health.foods.first(where: { $0.id == id })
        else { throw ClewFood.Problem(message: "No saved food has that ID. Read get_food first.") }
        guard existing.origin == .cooked else {
            throw ClewFood.Problem(message: "Only a home-cooked dish can be updated with cook_dish.")
        }
        return id
    }

    func changeFood(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        guard
            let id = call.arguments["food_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let old = health.foods.first(where: { $0.id == id })
        else { throw ClewFood.Problem(message: "No saved food has that ID. Read get_food first.") }
        if try ClewFood.isDeletion(call.arguments["delete"]) {
            let change = try await health.deleteFood(id: id)
            return foodChanged(call, title: "Deleted saved food", detail: old.name, undo: change, output: [:])
        }
        let updated = try ClewFood.rename(old, name: call.arguments["name"])
        let change = try await health.save(updated)
        return foodChanged(
            call,
            title: "Renamed food",
            detail: updated.name,
            undo: change,
            output: ["food": ClewFood.record(of: updated)]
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
