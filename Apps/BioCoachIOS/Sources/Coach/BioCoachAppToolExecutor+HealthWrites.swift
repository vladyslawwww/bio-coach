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
        let dayID = health.currentDayId
        let previousManual = health.manualByDayId[dayID]
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        if let tagArray = args["tags"]?.arrayValue {
            health.draft.tags = tagArray.compactMap(\.stringValue)
        }
        guard await health.saveCheckIn() else {
            return errorOutcome(tool: "log_check_in", message: "Could not save check-in")
        }
        let undo = encodeUndoPayload(
            prefix: "restore_daily_checkin",
            value: DailyCheckInUndoSnapshot(dayID: dayID, previousManual: previousManual)
        )
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_check_in",
                title: "Logged check-in",
                detail: "Mood \(mood) · Energy \(energy) · Stress \(stress)",
                isMutation: true,
                undoPayload: undo
            )
        )
    }

    private func toolLogWellness(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let kind = args["type"]?.stringValue?.lowercased() ?? "water"
        if kind == "supplement" {
            return await logWellnessSupplement(args)
        }
        return await logWellnessBeverage(args)
    }

    private func toolSaveMemory(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let content = args["content"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !content.isEmpty else {
            return errorOutcome(tool: "save_memory", message: "Missing content")
        }
        let category = args["category"]?.stringValue ?? "general"
        let note = CoachMemoryNote(category: category, content: content, updatedAt: health.now())
        do {
            if let existing = try await memoryRepository.loadMemories().first(where: {
                $0.category.caseInsensitiveCompare(category) == .orderedSame
                    && $0.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(content) == .orderedSame
            }) {
                return BYOKToolExecutionOutcome(
                    output: .object(["ok": .bool(true), "id": .string(existing.id.uuidString)]),
                    actionRecord: CoachToolActionRecord(
                        toolName: "save_memory", title: "Memory already saved", detail: ""
                    )
                )
            }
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
