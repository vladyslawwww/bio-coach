import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeHealthWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        if let extended = await executeExtendedWellnessTool(call) {
            return extended
        }
        switch call.name {
        case "log_check_in": return await toolLogCheckIn(call.arguments)
        case "log_wellness": return await toolLogWellness(call.arguments)
        case "log_body_weight": return await toolLogBodyWeight(call.arguments)
        case "save_memory": return await toolSaveMemory(call.arguments)
        case "delete_memory": return await toolDeleteMemory(call.arguments)
        default: return nil
        }
    }

    private func toolLogCheckIn(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let rawMood = args["mood"]?.intValue,
            let rawEnergy = args["energy"]?.intValue,
            let rawStress = args["stress"]?.intValue
        else {
            return errorOutcome(tool: "log_check_in", message: "mood, energy, and stress (1-5) are required")
        }
        let mood = max(1, min(rawMood, 5))
        let energy = max(1, min(rawEnergy, 5))
        let stress = max(1, min(rawStress, 5))
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        if let tagArray = args["tags"]?.arrayValue {
            health.draft.tags = tagArray.compactMap(\.stringValue)
        }
        await health.saveCheckIn()
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_check_in",
                title: "Logged check-in",
                detail: "Mood \(mood) · Energy \(energy) · Stress \(stress)",
                isMutation: true
            )
        )
    }

    private func toolLogWellness(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let kind = args["type"]?.stringValue?.lowercased() ?? "water"
        if kind == "supplement" {
            let name = args["supplement_name"]?.stringValue
            guard let log = await wellness.logQuickSupplement(name: name, at: Date()) else {
                return errorOutcome(
                    tool: "log_wellness",
                    message: wellness.status ?? "Could not log supplement"
                )
            }
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "supplement": .string(log.scheduleName)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "log_wellness",
                    title: "Logged supplement",
                    detail: log.scheduleName,
                    isMutation: true
                )
            )
        }
        let beverage = args["beverage_kind"]?.stringValue.flatMap(BeverageKind.init(rawValue:)) ?? .water
        let rawAmount: Int = if let bottles = args["bottles"]?.intValue, bottles > 0 {
            bottles * wellness.todayBottleSizeMl
        } else {
            max(50, min(args["amount_ml"]?.intValue ?? wellness.todayBottleSizeMl, 4000))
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

    private func toolSaveMemory(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let content = args["content"]?.stringValue, !content.isEmpty else {
            return errorOutcome(tool: "save_memory", message: "Missing content")
        }
        let note = CoachMemoryNote(
            category: args["category"]?.stringValue ?? "general",
            content: content,
            updatedAt: Date()
        )
        do {
            try await memoryRepository.save(note)
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(note.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "save_memory",
                    title: "Remembered",
                    detail: note.content,
                    isMutation: true,
                    undoPayload: "delete_memory:\(note.id.uuidString)"
                )
            )
        } catch {
            return errorOutcome(tool: "save_memory", message: "Could not save memory")
        }
    }

    private func toolDeleteMemory(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let id = args["id"]?.stringValue.flatMap(UUID.init) else {
            return errorOutcome(tool: "delete_memory", message: "Invalid memory id")
        }
        do {
            try await memoryRepository.delete(id: id)
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_memory",
                    title: "Forgot memory",
                    detail: "Removed from long-term memory",
                    isMutation: true
                )
            )
        } catch {
            return errorOutcome(tool: "delete_memory", message: "Could not delete memory")
        }
    }
}
