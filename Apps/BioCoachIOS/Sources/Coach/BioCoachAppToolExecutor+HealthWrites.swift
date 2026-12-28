import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeHealthWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "log_check_in": await toolLogCheckIn(call.arguments)
        case "log_wellness": await toolLogWellness(call.arguments)
        case "log_body_weight": await toolLogBodyWeight(call.arguments)
        case "save_memory": await toolSaveMemory(call.arguments)
        case "delete_memory": await toolDeleteMemory(call.arguments)
        default: nil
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
        let amount = max(50, min(args["amount_ml"]?.intValue ?? 250, 4000))
        let saved = await wellness.logCustomWater(amountMillilitres: amount, at: Date())
        guard saved else {
            return errorOutcome(tool: "log_wellness", message: wellness.status ?? "Could not log water")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "amount_ml": .number(Double(amount))]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_wellness",
                title: "Logged water",
                detail: "\(amount) ml",
                isMutation: true
            )
        )
    }

    private func toolLogBodyWeight(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let kg = args["weight_kg"]?.doubleValue, kg > 20, kg < 350 else {
            return errorOutcome(tool: "log_body_weight", message: "Invalid weight_kg")
        }
        let entry = MeasurementEntryDraft(
            id: UUID(),
            date: Date(),
            weight: kg,
            waist: nil,
            hip: nil,
            appleHealthWeight: nil,
            photoIDs: [],
            skippedPhoto: true
        )
        await measurements.saveCheckIn(entry)
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "weight_kg": .number(kg)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_body_weight",
                title: "Logged body weight",
                detail: String(format: "%.1f kg", kg),
                isMutation: true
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
