import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
    func logWellnessSupplement(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let name = args["supplement_name"]?.stringValue
        let existingIDs = Set(wellness.snapshot.supplements.map(\.id))
        guard let log = await wellness.logSupplement(named: name, at: Date()) else {
            return errorOutcome(tool: "log_wellness", message: wellness.status ?? "Could not log supplement")
        }
        let createdScheduleID = existingIDs.contains(log.scheduleID) ? nil : log.scheduleID
        let undo: String? = if let createdScheduleID {
            encodeUndoPayload(
                prefix: "undo_quick_supplement",
                value: QuickSupplementUndoSnapshot(logID: log.id, createdScheduleID: createdScheduleID)
            )
        } else {
            encodeUndoPayload(prefix: "delete_supplement_logs", value: [log.id])
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "supplement": .string(log.scheduleName)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_wellness",
                title: "Logged supplement",
                detail: log.scheduleName,
                isMutation: true,
                undoPayload: undo
            )
        )
    }

    func logWellnessBeverage(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let beverage = args["beverage_kind"]?.stringValue.flatMap(BeverageKind.init(rawValue:)) ?? .water
        guard let rawAmount = resolveBeverageMillilitres(args) else {
            return errorOutcome(tool: "log_wellness", message: "Beverage bottles/amount out of valid range")
        }
        guard let log = await wellness.logBeverage(amountMillilitres: rawAmount, kind: beverage, at: Date())
        else {
            return errorOutcome(tool: "log_wellness", message: wellness.status ?? "Could not log hydration")
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "amount_ml": .number(Double(log.amountMillilitres)),
                "effective_ml": .number(Double(log.effectiveHydrationMillilitres)),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_wellness",
                title: "Logged \(beverage.displayName)",
                detail: "\(log.amountMillilitres) mL (\(log.effectiveHydrationMillilitres) mL net)",
                isMutation: true,
                undoPayload: "delete_water:\(log.id.uuidString)"
            )
        )
    }

    private func resolveBeverageMillilitres(_ args: [String: BYOKJSONValue]) -> Int? {
        if let bottleVal = args["bottles"] {
            guard let bottles = bottleVal.intValue, (1 ... 20).contains(bottles) else { return nil }
            let product = bottles
                .multipliedReportingOverflow(by: wellness.snapshot.waterRoutine.bottleAmountMillilitres)
            guard !product.overflow, (50 ... 10000).contains(product.partialValue) else { return nil }
            return product.partialValue
        }
        if let amountVal = args["amount_ml"] {
            guard let amount = amountVal.intValue, (50 ... 10000).contains(amount) else { return nil }
            return amount
        }
        return wellness.snapshot.waterRoutine.bottleAmountMillilitres
    }
}
