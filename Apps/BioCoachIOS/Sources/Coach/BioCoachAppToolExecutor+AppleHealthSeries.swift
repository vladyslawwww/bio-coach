import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachToolCatalog {
    static let appleHealthSeriesTool = tool(
        "get_apple_health_series",
        "Read ECG waveforms, heartbeat intervals, or workout route coordinates from a sample returned by "
            + "get_apple_health_samples. Requires user approval.",
        props: [
            "type": prop("string", "The series identifier from get_apple_health_samples."),
            "id": prop("string", "The sample UUID returned by get_apple_health_samples."),
            "offset": prop("integer", "Use next_offset for subsequent pages. Defaults to 0."),
        ],
        required: ["type", "id"]
    )
}

extension BioCoachAppToolExecutor {
    func readAppleHealthSeries(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let offset = call.arguments["offset"].map(\.intValue) ?? 0
        guard
            !reviewOnly,
            health.canRefreshAppleHealth,
            let source = health.dataSource as? AppleHealthKitDataSource,
            let type = call.arguments["type"]?.stringValue,
            AppleHealthKitDataSource.coachSeriesIdentifiers.contains(type),
            let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let offset,
            offset >= 0
        else { return errorOutcome(
            tool: call.name,
            message: "Provide an accessible Apple Health series type and sample UUID."
        ) }
        guard await approve(
            "Share up to 150 points from this Apple Health series with your AI provider?\n\n\(type)\n\(id)"
        ), health.canRefreshAppleHealth, !Task.isCancelled else {
            return errorOutcome(
                tool: call.name,
                message: "Apple Health series sharing was declined. Do not retry."
            )
        }
        do {
            let page = try await source.fetchCoachSeries(type: type, id: id, offset: offset)
            guard health.canRefreshAppleHealth, !Task.isCancelled else {
                return errorOutcome(tool: call.name, message: "Apple Health sharing is no longer available.")
            }
            return BYOKToolExecutionOutcome(
                output: .object([
                    "points": .array(page.points.map { .object($0.mapValues(BYOKJSONValue.number)) }),
                    "next_offset": page.nextOffset.map { .number(Double($0)) } ?? .null,
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Read Apple Health series",
                    detail: "\(page.points.count) points"
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Apple Health could not read this series.")
        }
    }
}
