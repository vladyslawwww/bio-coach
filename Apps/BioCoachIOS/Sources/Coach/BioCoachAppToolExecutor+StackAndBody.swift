import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func toolManageSupplementStack(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let action = args["action"]?.stringValue?.lowercased() ?? "upsert"
        if action == "take_all_due" {
            guard let logged = await wellness.logAllDueSupplements() else {
                return errorOutcome(
                    tool: "manage_supplement_stack",
                    message: "Could not log due supplements"
                )
            }
            let undo = logged.isEmpty
                ? nil
                : encodeUndoPayload(prefix: "delete_supplement_logs", value: logged.map(\.id))
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "logged_count": .number(Double(logged.count))]),
                actionRecord: CoachToolActionRecord(
                    toolName: "manage_supplement_stack",
                    title: "Logged due stack",
                    detail: "\(logged.count) supplement\(logged.count == 1 ? "" : "s")",
                    isMutation: !logged.isEmpty,
                    undoPayload: undo
                )
            )
        }
        guard let name = args["name"]?.stringValue, !name.isEmpty else {
            return errorOutcome(tool: "manage_supplement_stack", message: "Supplement name is required")
        }
        if action == "delete" {
            return await deleteStackItem(named: name)
        }
        return await upsertStackItem(named: name, args: args)
    }

    private func deleteStackItem(named name: String) async -> BYOKToolExecutionOutcome {
        guard let target = wellness.snapshot.allSupplements.first(where: {
            $0.name.caseInsensitiveCompare(name) == .orderedSame
        }) else {
            return errorOutcome(tool: "manage_supplement_stack", message: "Supplement not found")
        }
        guard await wellness.deleteSupplementStackItem(id: target.id) else {
            return errorOutcome(tool: "manage_supplement_stack", message: "Delete failed")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "manage_supplement_stack",
                title: "Removed supplement",
                detail: target.name,
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: "restore_stack_item", value: target)
            )
        )
    }

    private func upsertStackItem(
        named name: String,
        args: [String: BYOKJSONValue]
    ) async -> BYOKToolExecutionOutcome {
        let existing = wellness.snapshot.allSupplements.first {
            $0.name.caseInsensitiveCompare(name) == .orderedSame
                && (args["brand"]?.stringValue == nil || $0.productLabel?.brand == args["brand"]?.stringValue)
        }
        let slot = args["timing_slot"]?.stringValue.flatMap(SupplementTimingSlot.init(rawValue:))
            ?? existing?.timingSlot ?? .morning
        let label = SupplementProductLabel(
            brand: args["brand"]?.stringValue ?? existing?.productLabel?.brand,
            ingredients: args["ingredients"]?.arrayValue?.compactMap(\.stringValue)
                ?? existing?.productLabel?.ingredients ?? []
        )
        do {
            let schedule = try SupplementSchedule(
                id: existing?.id ?? UUID(),
                name: name,
                amount: args["amount"]?.stringValue ?? existing?.amount ?? "1",
                unit: args["unit"]?.stringValue ?? existing?.unit ?? "serving",
                scheduledMinuteOfDay: slot.defaultMinuteOfDay,
                timingSlot: slot,
                notes: args["notes"]?.stringValue ?? existing?.notes,
                productLabel: label
            )
            guard await wellness.saveSupplementStackItem(schedule) else {
                return errorOutcome(tool: "manage_supplement_stack", message: "Save failed")
            }
            let undo = existing.map { encodeUndoPayload(prefix: "restore_stack_item", value: $0) }
                ?? "delete_stack_item:\(schedule.id.uuidString)"
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(schedule.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "manage_supplement_stack",
                    title: "Saved to stack",
                    detail: "\(schedule.name) (\(slot.displayName))",
                    isMutation: true,
                    undoPayload: undo
                )
            )
        } catch {
            return errorOutcome(tool: "manage_supplement_stack", message: "Invalid supplement details")
        }
    }
}
