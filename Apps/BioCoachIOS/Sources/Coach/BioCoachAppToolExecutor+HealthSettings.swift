import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachAppToolExecutor {
    private struct HealthSourceUndo: Codable {
        let source: HealthSource
        let connected: Bool
    }

    /// Payload saved in chats before undo checked for later edits.
    private struct MeasurementScheduleUndo: Codable {
        let schedule: MeasurementCheckInSchedule?
    }

    func writeHealthSource(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let source = call.arguments["source"]?.stringValue.flatMap(HealthSource.init(rawValue:)),
            let connected = call.arguments["connected"]?.boolValue
        else { return errorOutcome(tool: call.name, message: "Provide a health source and connection state.")
        }
        let previouslyConnected = health.sourceConnections.isConnected(source)
        if connected != previouslyConnected {
            guard await applyHealthSource(source, connected: connected) else {
                return errorOutcome(
                    tool: call.name,
                    message: "Could not change the source connection. Manage iOS access in Health Settings."
                )
            }
        }
        let undo = HealthSourceUndo(source: source, connected: previouslyConnected)
        return settingChange(
            call,
            title: connected ? "Connected \(source.displayName)" : "Disconnected \(source.displayName)",
            undo: encodeUndoPayload(prefix: "restore_health_source", value: undo)
        )
    }

    func writeMeasurementSchedule(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            let previous = try await measurements.repository.snapshot().schedule
            let next: MeasurementCheckInSchedule?
            if call.arguments["clear"]?.boolValue == true {
                next = nil
            } else {
                let weekdayValues = call.arguments["weekdays"]?.arrayValue ?? []
                let weekdays = weekdayValues.compactMap(\.intValue)
                guard
                    weekdays.count == weekdayValues.count,
                    let minute = call.arguments["minute_of_day"]?.intValue,
                    call.arguments["cadence_days"] == nil || call.arguments["cadence_days"]?.intValue != nil
                else { return errorOutcome(
                    tool: call.name,
                    message: "Provide weekdays and a local minute of day."
                ) }
                next = try MeasurementCheckInSchedule(
                    weekdays: Set(weekdays),
                    minuteOfDay: minute,
                    includesProgressPhoto: call.arguments["include_progress_photo"]?.boolValue
                        ?? previous?.includesProgressPhoto ?? true,
                    cadenceDays: call.arguments["cadence_days"]?.intValue ?? previous?.cadenceDays
                )
            }
            try await measurements.repository.saveSchedule(next)
            await measurements.refresh()
            return settingChange(
                call,
                title: "Updated measurement schedule",
                undo: encodeUndoPayload(
                    prefix: "restore_measurement_schedule",
                    value: GuardedUndo(expected: next, previous: previous)
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not save the measurement schedule.")
        }
    }

    func undoAppSetting(kind: String, payload: String) async -> Bool? {
        switch kind {
        case "restore_daily_nutrition_goals":
            return await undoDailyNutritionGoals(payload)
        case "restore_nutrition_targets":
            return await undoNutritionTargets(payload)
        case "restore_app_preferences":
            guard let values: [String: BYOKJSONValue] = decodeUndoPayload(base64: payload)
            else { return false }
            await applyAppPreferences(values)
            return true
        case "restore_health_source":
            guard let undo: HealthSourceUndo = decodeUndoPayload(base64: payload) else { return false }
            return await applyHealthSource(undo.source, connected: undo.connected)
        case "restore_measurement_schedule":
            return await undoMeasurementSchedule(payload)
        default:
            return nil
        }
    }

    private func undoMeasurementSchedule(_ payload: String) async -> Bool {
        do {
            let schedule: MeasurementCheckInSchedule?
            if let undo: GuardedUndo<MeasurementCheckInSchedule> = decodeUndoPayload(base64: payload) {
                guard try await undo.applies(to: measurements.repository.snapshot().schedule)
                else { return false }
                schedule = undo.previous
            } else {
                guard let undo: MeasurementScheduleUndo = decodeUndoPayload(base64: payload)
                else { return false }
                schedule = undo.schedule
            }
            try await measurements.repository.saveSchedule(schedule)
            await measurements.refresh()
            return true
        } catch {
            return false
        }
    }

    private func applyHealthSource(_ source: HealthSource, connected: Bool) async -> Bool {
        guard connected else { return await health.disconnect(source) }
        do {
            try await health.reconnect(source, requestPermissions: false)
            return true
        } catch {
            return false
        }
    }
}
