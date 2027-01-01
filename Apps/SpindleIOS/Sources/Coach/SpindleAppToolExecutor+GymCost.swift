import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
    static let gymFeeTool = tool(
        "set_gym_fee",
        "Save what the gym costs each month. get_gym_profiles then reports the cost of each visit.",
        props: ["monthly_fee": prop("number", "Monthly price in the user's currency. 0 clears it.")],
        required: ["monthly_fee"]
    )
}

extension SpindleAppToolExecutor {
    /// The month so far, in the currency of the user's region.
    var gymCost: BYOKJSONValue {
        let cost = trainingStore.gymROI
        return .object([
            "monthly_fee": .number(cost.monthlyFee),
            "currency": .string(cost.currencyCode),
            "visits_this_month": .number(Double(cost.visitsInPeriod)),
            "cost_per_visit": cost.costPerVisit.map(BYOKJSONValue.number) ?? .null,
        ])
    }

    func setGymFee(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = trainingStore.state.monthlyFee
        guard
            let fee = call.arguments["monthly_fee"]?.doubleValue, (0 ... 100_000).contains(fee),
            await trainingStore.coordinator.updateMonthlyFee(fee)
        else { return errorOutcome(tool: call.name, message: "The gym fee could not be saved.") }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "gym_cost": gymCost]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Saved the gym fee",
                detail: fee.formatted(.currency(code: trainingStore.currencyCode)),
                isMutation: true,
                undoPayload: encodeUndoPayload(
                    prefix: "restore_gym_fee",
                    value: GuardedUndo(expected: fee, previous: previous)
                )
            )
        )
    }

    func undoGymFee(base64: String) async -> Bool {
        guard
            let undo: GuardedUndo<Double> = decodeUndoPayload(base64: base64),
            undo.applies(to: trainingStore.state.monthlyFee)
        else { return false }
        return await trainingStore.coordinator.updateMonthlyFee(undo.previous ?? 0)
    }
}
