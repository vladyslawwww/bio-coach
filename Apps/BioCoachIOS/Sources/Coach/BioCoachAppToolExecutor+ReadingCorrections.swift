import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    struct ReadingUndo: Codable {
        let original: BodyMeasurementReading
        let expected: BodyMeasurementReading?
    }

    func changeBodyReading(_ call: BYOKToolCall, removing: Bool) async -> BYOKToolExecutionOutcome {
        do {
            let snapshot = try await measurements.repository.snapshot()
            guard
                let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
                let checkIn = snapshot.checkIns.first(where: { $0.readings.contains { $0.id == id } }),
                let prior = checkIn.readings.first(where: { $0.id == id && $0.source == .manualEntry })
            else { return errorOutcome(tool: call.name, message: "Provide a manual body reading UUID.") }
            let updated = try revisedReading(prior: prior, call: call, removing: removing)
            guard try await measurements.repository.replaceReading(
                checkInID: checkIn.id, id: id, expected: prior, replacement: updated
            ) else { return errorOutcome(
                tool: call.name,
                message: "Body reading changed. Read it again before editing."
            ) }
            await measurements.refresh()
            onDataChanged()
            return settingChange(
                call,
                title: removing ? "Removed body reading" : "Corrected body reading",
                undo:
                encodeUndoPayload(
                    prefix: "restore_body_reading", value: ReadingUndo(original: prior, expected: updated)
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not save the body reading correction.")
        }
    }

    func revisedReading(
        prior: BodyMeasurementReading,
        call: BYOKToolCall,
        removing: Bool
    ) throws -> BodyMeasurementReading? {
        if removing {
            return nil
        }
        guard let value = call.arguments["value"]?.doubleValue else {
            throw DomainValidationError.invalidBodyMeasurement
        }
        return try BodyMeasurementReading(
            id: prior.id,
            checkInID: prior.checkInID,
            kind: prior.kind,
            value: value,
            recordedAt: prior.recordedAt,
            source: prior.source,
            tapeMethod: prior.tapeMethod
        )
    }

    func undoBodyReading(_ payload: String) async -> Bool {
        guard let undo: ReadingUndo = decodeUndoPayload(base64: payload) else { return false }
        do {
            guard try await measurements.repository.replaceReading(
                checkInID: undo.original.checkInID,
                id: undo.original.id,
                expected: undo.expected,
                replacement: undo.original
            ) else { return false }
            await measurements.refresh()
            onDataChanged()
            return true
        } catch { return false }
    }
}
