import Foundation
import SpindleClew
import SpindleDomain
import SpindlePersistence

/// Reading, logging, cooking and correcting food for Clew.
extension SpindleAppToolExecutor {
    private static let foodUndoKind = "undo_food_change"

    func executeFoodTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        do {
            switch call.name {
            case "get_food": return try await findFood(call)
            case "get_food_log": return try readFoodLog(call)
            case "log_food", "cook_dish", "change_food", "change_food_entry":
                return try await executeFoodWrite(call)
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

    private func executeFoodWrite(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        guard !health.isFoodLogUnreadable else { throw FoodLogError.unavailable }
        return switch call.name {
        case "log_food": try await logFood(call)
        case "cook_dish": try await cookDish(call)
        case "change_food": try await changeFood(call)
        default: try await changeFoodEntry(call)
        }
    }

    /// A new chat turn forgets what an earlier one looked up, except foods in the table, whose IDs are fixed.
    func foodItems(_ items: BYOKJSONValue?, eatenAt time: Date) async throws -> [ClewFood] {
        await foodFinder.loadReference()
        return try ClewFood.items(items, loggedAt: time) { id in
            if let saved = health.foods.first(where: { $0.id == id }) {
                return saved
            }
            // Logging a food saves it, which would bring back one that was just deleted.
            guard !deletedFoods.contains(id) else { return nil }
            return foundFoods[id] ?? foodFinder.reference?.foods.first { $0.id == id }
        }
    }

    func logFood(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        let time = try ClewFood.time(
            call.arguments["eaten_at"], now: health.now(), calendar: health.calendar
        )
        let items = try await foodItems(call.arguments["items"], eatenAt: time)
        let change = try await health.log(items.map(\.entry), of: items.map(\.food))
        let names = items.map(\.food.name).joined(separator: ", ")
        let energy = FoodTotals(items.map(\.entry)).energyKcal.kcal
        let output: [String: BYOKJSONValue] = [
            "entries": .array(items
                .map { ClewFood.record(of: $0.entry, timeZone: health.calendar.timeZone) }),
            "day_energy_kcal": .number(FoodTotals(health.foodEntries(on: time)).energyKcal.rounded()),
        ]
        return foodChanged(
            call, title: "Logged food", detail: "\(names), \(energy)", undo: change, output: output
        )
    }

    func foodChanged(
        _ call: BYOKToolCall,
        title: String,
        detail: String,
        undo: FoodLogChange,
        output: [String: BYOKJSONValue]
    ) -> BYOKToolExecutionOutcome {
        onDataChanged()
        return BYOKToolExecutionOutcome(
            output: .object(output.merging(["ok": .bool(true)]) { value, _ in value }),
            actionRecord: ClewFood.actionRecord(
                toolName: call.name,
                title: title,
                detail: detail,
                isEmptyChange: undo.isEmpty,
                undoPayload: encodeUndoPayload(prefix: Self.foodUndoKind, value: undo)
            )
        )
    }

    func undoFood(kind: String, payload: String) async -> Bool? {
        guard kind == Self.foodUndoKind else { return nil }
        guard let change: FoodLogChange = decodeUndoPayload(base64: payload) else { return false }
        do {
            guard try await health.undo(change) else { return false }
            onDataChanged()
            return true
        } catch {
            return false
        }
    }
}
