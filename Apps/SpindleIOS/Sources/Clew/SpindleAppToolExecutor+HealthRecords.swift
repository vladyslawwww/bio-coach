import Foundation
import SpindleClew
import SpindleDomain
import SpindlePersistence

extension SpindleAppToolExecutor {
    private struct HealthRecordUndo: Codable {
        let id: UUID
        let expected: ClewHealthRecord?
        let previous: ClewHealthRecord?
    }

    func executeHealthRecordTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        guard [
            "get_clew_health_records", "save_clew_health_record", "delete_clew_health_record",
        ].contains(call.name) else { return nil }
        do {
            let records = try await clewHealthRecords.records()
            if call.name == "get_clew_health_records" {
                return readHealthRecords(call, records: records)
            }
            let suppliedID = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:))
            let prior = records.first { $0.id == suppliedID }
            guard call.arguments["id"] == nil || prior != nil else {
                return errorOutcome(tool: call.name, message: "Health record UUID was not found.")
            }
            let id = prior?.id ?? UUID()
            let next: ClewHealthRecord?
            if call.name == "delete_clew_health_record" {
                guard prior != nil else { return errorOutcome(
                    tool: call.name,
                    message: "Supply a record UUID."
                ) }
                next = nil
            } else {
                next = try parseHealthRecord(call.arguments, id: id, prior: prior)
            }
            guard try await clewHealthRecords.replace(id: id, expected: prior, with: next) else {
                return errorOutcome(
                    tool: call.name,
                    message: "Health record changed. Read it again before editing."
                )
            }
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(id.uuidString)]),
                actionRecord: ClewToolActionRecord(
                    toolName: call.name,
                    title: next == nil ? "Removed health record" : "Saved health record",
                    detail: "",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(
                        prefix: "restore_clew_health_record",
                        value: HealthRecordUndo(id: id, expected: next, previous: prior)
                    )
                )
            )
        } catch { return errorOutcome(tool: call.name, message: "Invalid or unavailable health record.") }
    }

    func undoClewHealthRecord(_ payload: String) async -> Bool {
        guard let undo: HealthRecordUndo = decodeUndoPayload(base64: payload) else { return false }
        do { return try await clewHealthRecords.replace(
            id: undo.id,
            expected: undo.expected,
            with: undo.previous
        ) } catch { return false }
    }
}
