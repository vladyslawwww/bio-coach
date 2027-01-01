import Foundation
import SpindleClew
import SpindleDomain

/// Reading, logging, cooking and correcting food for Clew.
extension SpindleAppToolExecutor {
    func executeFoodTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        do {
            switch call.name {
            case "get_food": return try await findFood(call)
            case "get_food_log": return try readFoodLog(call)
            case "log_food": return try await logFood(call)
            case "cook_dish": return try await cookDish(call)
            case "change_food_entry": return try await changeFoodEntry(call)
            default: return nil
            }
        } catch let problem as ClewFood.Problem {
            return errorOutcome(tool: call.name, message: problem.message)
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "Could not save or read the food log. Nothing changed."
            )
        }
    }

    /// A new chat turn forgets what an earlier one looked up, except foods in the table, whose IDs are fixed.
    func foodItems(_ items: BYOKJSONValue?, eatenAt time: Date) async throws -> [ClewFood] {
        await foodFinder.loadReference()
        return try ClewFood.items(items, loggedAt: time) { id in
            health.foods.first { $0.id == id } ?? foundFoods[id]
                ?? foodFinder.reference?.foods.first { $0.id == id }
        }
    }

    func logFood(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        let time = try ClewFood.time(
            call.arguments["eaten_at"]?.stringValue, now: health.now(), calendar: health.calendar
        )
        let items = try await foodItems(call.arguments["items"], eatenAt: time)
        let undo = FoodLogUndo(
            remove: items.map(\.entry.id),
            restore: [],
            forget: items.map(\.food.id).filter { id in !health.foods.contains { $0.id == id } }
        )
        do {
            for item in items {
                try await health.log(item.entry, of: item.food)
            }
        } catch {
            try await health.undo(undo)
            throw error
        }
        let names = items.map(\.food.name).joined(separator: ", ")
        let energy = FoodTotals(items.map(\.entry)).energyKcal.kcal
        let output: [String: BYOKJSONValue] = [
            "entries": .array(items
                .map { ClewFood.record(of: $0.entry, timeZone: health.calendar.timeZone) }),
            "day_energy_kcal": .number(FoodTotals(health.foodEntries(on: time)).energyKcal.rounded()),
        ]
        return foodChanged(
            call, title: "Logged food", detail: "\(names), \(energy)", undo: undo, output: output
        )
    }

    func foodChanged(
        _ call: BYOKToolCall,
        title: String,
        detail: String,
        undo: FoodLogUndo,
        output: [String: BYOKJSONValue]
    ) -> BYOKToolExecutionOutcome {
        onDataChanged()
        return BYOKToolExecutionOutcome(
            output: .object(output.merging(["ok": .bool(true)]) { value, _ in value }),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: title,
                detail: detail,
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: FoodLogUndo.kind, value: undo)
            )
        )
    }

    func undoFood(kind: String, payload: String) async -> Bool? {
        guard kind == FoodLogUndo.kind else { return nil }
        guard let undo: FoodLogUndo = decodeUndoPayload(base64: payload) else { return false }
        do {
            try await health.undo(undo)
            onDataChanged()
            return true
        } catch {
            return false
        }
    }
}
