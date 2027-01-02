import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func findFood(_ call: BYOKToolCall) async throws -> BYOKToolExecutionOutcome {
        await foodFinder.loadReference()
        let foods: [Food]
        if let barcode = call.arguments["barcode"]?.stringValue {
            guard (8 ... 14).contains(barcode.count), barcode.allSatisfy({ $0.isASCII && $0.isNumber }) else {
                throw ClewFood.Problem(message: "A barcode has 8 to 14 digits.")
            }
            foods = try await [food(scanned: barcode)]
        } else {
            foodFinder.query = call.arguments["query"]?.stringValue ?? ""
            foods = Array(foodFinder.results(in: health.foods).prefix(8))
        }
        for food in foods {
            foundFoods[food.id] = food
        }
        guard !foods.isEmpty else {
            throw ClewFood.Problem(message: "Nothing found. Try one plainer name, then estimate it.")
        }
        return read(call, title: "Looked up food", output: ["foods": .array(foods.map(ClewFood.record(of:)))])
    }

    private func food(scanned barcode: String) async throws -> Food {
        if let saved = health.food(barcode: barcode) {
            return saved
        }
        if let found = await foodFinder.lookUp(barcode) {
            return found
        }
        if case let .failed(_, message) = foodFinder.scan {
            throw ClewFood.Problem(message: message)
        }
        throw ClewFood.Problem(
            message: "Open Food Facts has no complete numbers for it. Ask for a photo of the nutrition table."
        )
    }

    func readFoodLog(_ call: BYOKToolCall) throws -> BYOKToolExecutionOutcome {
        guard !health.isFoodLogUnreadable else { throw FoodLogError.unavailable }
        let calendar = health.calendar
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let last = try ClewFood.time(
            call.arguments["date"], now: health.now(), calendar: calendar
        )
        let count = min(max(call.arguments["days"]?.intValue ?? 1, 1), 31)
        let days = (0 ..< count).compactMap { gregorian.date(byAdding: .day, value: -$0, to: last) }
        var output: [String: BYOKJSONValue] = [
            "days": .array(days.map { day in
                ClewFood.record(
                    of: FoodTotals(health.foodEntries(on: day)),
                    day: DailyHealthSnapshot.dayIdentifier(for: day, calendar: gregorian)
                )
            }),
            "goals": .object(nutritionGoalJSON()),
        ]
        if count <= 3 {
            output["entries"] = .array(days.flatMap(health.foodEntries(on:)).map {
                ClewFood.record(of: $0, timeZone: calendar.timeZone)
            })
        }
        return read(call, title: "Read the food log", output: output)
    }

    private func read(
        _ call: BYOKToolCall,
        title: String,
        output: [String: BYOKJSONValue]
    ) -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(output),
            actionRecord: ClewToolActionRecord(toolName: call.name, title: title, detail: "")
        )
    }
}
