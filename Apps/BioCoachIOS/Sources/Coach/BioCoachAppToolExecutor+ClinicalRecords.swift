import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachToolCatalog {
    static let clinicalRecordTool = tool(
        "get_apple_health_clinical_record",
        "Read one Apple Health clinical record in FHIR format.",
        props: [
            "type": prop("string", "The clinical type identifier from get_apple_health_samples."),
            "id": prop("string", "The record UUID returned by get_apple_health_samples."),
            "offset": prop("integer", "Use next_offset for subsequent pages. Defaults to 0."),
        ],
        required: ["type", "id"]
    )
}

extension BioCoachAppToolExecutor {
    func readAppleHealthClinicalRecord(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard !reviewOnly, UserDefaults.standard.bool(forKey: CoachCalendarPreferences.rawHealthKey) else {
            return errorOutcome(
                tool: call.name,
                message: "Enable detailed Apple Health sharing in Coach Settings."
            )
        }
        let offset = call.arguments["offset"].map(\.intValue) ?? 0
        guard
            !reviewOnly,
            health.canRefreshAppleHealth,
            let source = health.dataSource as? AppleHealthKitDataSource,
            let type = call.arguments["type"]?.stringValue,
            let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let offset,
            offset >= 0
        else { return errorOutcome(tool: call.name, message: "Provide a clinical type and record UUID.") }
        guard health.canRefreshAppleHealth, !Task.isCancelled else {
            return errorOutcome(
                tool: call.name,
                message: "Clinical record is unavailable or the request was cancelled."
            )
        }
        do {
            let page = try await source.fetchCoachClinicalRecord(type: type, id: id, offset: offset)
            guard health.canRefreshAppleHealth, !Task.isCancelled else {
                return errorOutcome(tool: call.name, message: "Apple Health sharing is no longer available.")
            }
            return BYOKToolExecutionOutcome(
                output: .object([
                    "fhir_text": .string(page.text),
                    "next_offset": page.nextOffset.map { .number(Double($0)) } ?? .null,
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name, title: "Read a clinical record", detail: type
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Apple Health could not read this clinical record.")
        }
    }
}
