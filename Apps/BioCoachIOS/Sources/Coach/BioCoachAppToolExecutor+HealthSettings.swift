import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachAppToolExecutor {
    private struct HealthSourceUndo: Codable {
        let source: HealthSource
        let connected: Bool
    }

    private struct MeasurementScheduleUndo: Codable {
        let schedule: MeasurementCheckInSchedule?
    }

    func requestAppDataAccess(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            switch call.arguments["source"]?.stringValue {
            case "appleHealth":
                guard let source = health.dataSource as? AppleHealthKitDataSource else {
                    return errorOutcome(tool: call.name, message: "Apple Health is unavailable.")
                }
                try await health.reconnect(.appleHealth)
                try await source.requestCoachHealthAuthorization()
            case "clinicalRecords":
                guard let source = health.dataSource as? AppleHealthKitDataSource else {
                    return errorOutcome(tool: call.name, message: "Apple Health is unavailable.")
                }
                try await health.reconnect(.appleHealth)
                try await source.requestClinicalHealthAuthorization()
            case "calendar":
                guard try await calendarSource.requestAccess() else {
                    return errorOutcome(tool: call.name, message: "Apple Calendar access was denied.")
                }
            default:
                return errorOutcome(
                    tool: call.name,
                    message: "Choose appleHealth, clinicalRecords, or calendar."
                )
            }
            return BYOKToolExecutionOutcome(
                output: .object(["request_completed": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name, title: "Requested data access", detail: "Permissions are set in iOS."
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "iOS could not complete the permission request.")
        }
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
                    message: "Could not change the health source connection."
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
                    let minute = call.arguments["minute_of_day"]?.intValue
                else { return errorOutcome(
                    tool: call.name,
                    message: "Provide weekdays and a local minute of day."
                ) }
                next = try MeasurementCheckInSchedule(
                    weekdays: Set(weekdays),
                    minuteOfDay: minute,
                    includesProgressPhoto: call.arguments["include_progress_photo"]?.boolValue
                        ?? previous?.includesProgressPhoto ?? true
                )
            }
            try await measurements.repository.saveSchedule(next)
            await measurements.refresh()
            return settingChange(
                call,
                title: "Updated measurement schedule",
                undo: encodeUndoPayload(
                    prefix: "restore_measurement_schedule",
                    value: MeasurementScheduleUndo(
                        schedule: previous
                    )
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not save the measurement schedule.")
        }
    }

    func undoAppSetting(kind: String, payload: String) async -> Bool? {
        switch kind {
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
            guard let undo: MeasurementScheduleUndo = decodeUndoPayload(base64: payload) else { return false }
            do {
                try await measurements.repository.saveSchedule(undo.schedule)
                await measurements.refresh()
                return true
            } catch {
                return false
            }
        default:
            return nil
        }
    }

    private func applyHealthSource(_ source: HealthSource, connected: Bool) async -> Bool {
        guard connected else { return await health.disconnect(source) }
        do {
            try await health.reconnect(source)
            return true
        } catch {
            return false
        }
    }
}
