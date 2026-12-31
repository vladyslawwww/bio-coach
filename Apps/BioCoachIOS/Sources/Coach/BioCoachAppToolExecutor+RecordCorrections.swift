import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeRecordCorrection(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "delete_caffeine": await deleteCaffeine(call)
        case "update_memory": await updateStoredMemory(call)
        case "remove_manual_health_entry": await removeManualHealthEntry(call)
        case "edit_body_reading": await changeBodyReading(call, removing: false)
        case "list_check_ins": await listCoachCheckIns(call)
        case "cancel_check_in": await cancelCoachCheckIn(call)
        default: nil
        }
    }

    private func deleteCaffeine(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let prior = wellness.snapshot.allCaffeineLogs.first(where: { $0.id == id }),
            await wellness.deleteCaffeineLog(id: id)
        else { return errorOutcome(tool: call.name, message: "Could not delete the caffeine entry.") }
        return settingChange(call, title: "Removed caffeine entry", undo: encodeUndoPayload(
            prefix: "restore_caffeine_entry", value: prior
        ))
    }

    private func updateStoredMemory(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            guard
                let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
                let content = call.arguments["content"]?.stringValue,
                !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                let prior = try await memoryRepository.loadMemories().first(where: { $0.id == id })
            else { return errorOutcome(tool: call.name, message: "Provide an existing memory UUID and text.")
            }
            let next = CoachMemoryNote(
                id: id,
                category: call.arguments["category"]?.stringValue ?? prior.category,
                content: content,
                updatedAt: health.now()
            )
            try await memoryRepository.save(next)
            return settingChange(call, title: "Updated Coach memory", undo: encodeUndoPayload(
                prefix: "restore_coach_memory", value: GuardedUndo(expected: next, previous: prior)
            ))
        } catch { return errorOutcome(tool: call.name, message: "Could not update Coach memory.") }
    }

    private func removeManualHealthEntry(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        if call.arguments["dataset"]?.stringValue == "body_reading" {
            return await changeBodyReading(call, removing: true)
        }
        guard
            let dayID = call.arguments["id"]?.stringValue, let prior = health.manualByDayId[dayID],
            let dataset = call.arguments["dataset"]?.stringValue,
            ["manual_nutrition", "daily_check_in"].contains(dataset)
        else { return errorOutcome(tool: call.name, message: "Provide a local date with a manual entry.")
        }
        let next: DailyHealthSnapshot?
        if dataset == "manual_nutrition" {
            guard prior.nutrition != nil else {
                return errorOutcome(tool: call.name, message: "No manual nutrition is saved on that day.")
            }
            next = prior.replacingNutrition(nil)
        } else {
            next = nil
        }
        guard await health.restoreManualCheckIn(dayID: dayID, previous: next) else {
            return errorOutcome(tool: call.name, message: "Could not remove the manual health entry.")
        }
        return settingChange(call, title: "Removed manual health entry", undo: encodeUndoPayload(
            prefix: "restore_daily_checkin", value: DailyCheckInUndoSnapshot(
                dayID: dayID,
                previousManual: prior
            )
        ))
    }

    func undoRecordCorrection(kind: String, payload: String) async -> Bool? {
        do {
            switch kind {
            case "restore_body_reading":
                return await undoBodyReading(payload)
            case "restore_measurement_entry":
                return await undoLegacyMeasurement(payload)
            case "restore_caffeine_entry":
                guard let prior: CaffeineIntakeLog = decodeUndoPayload(base64: payload) else { return false }
                try await wellness.repository.restoreCaffeineLog(prior)
                await wellness.refresh()
            case "restore_coach_memory":
                guard
                    let undo: GuardedUndo<CoachMemoryNote> = decodeUndoPayload(base64: payload),
                    let prior = undo.previous,
                    try await undo.applies(to: memoryRepository.loadMemories().first { $0.id == prior.id })
                else { return false }
                try await memoryRepository.save(prior)
            case "restore_coach_reminder":
                guard let prior: Date = decodeUndoPayload(base64: payload) else { return false }
                _ = try await CoachFollowUp.schedule(prior)
            default:
                return nil
            }
            return true
        } catch { return false }
    }

    private func undoLegacyMeasurement(_ payload: String) async -> Bool {
        guard let prior: MeasurementCheckIn = decodeUndoPayload(base64: payload) else { return false }
        do {
            try await measurements.repository.save(prior)
            await measurements.refresh()
            onDataChanged()
            return true
        } catch { return false }
    }
}
