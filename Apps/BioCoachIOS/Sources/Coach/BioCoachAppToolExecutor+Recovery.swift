import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachToolCatalog {
    static let recoveryMetricTool = tool(
        "get_apple_health_recovery_metrics",
        "Read basal energy, oxygen saturation, respiratory rate, VO₂ max, and wrist temperature "
            +
            "with Apple Health sources and timestamps. Use get_health for sleep stages.",
        props: ["days": prop("integer", "Lookback in days, from 1 to 30. Defaults to 7.")]
    )
}

extension BioCoachAppToolExecutor {
    func readRecoveryMetrics(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard !reviewOnly, UserDefaults.standard.bool(forKey: CoachCalendarPreferences.rawHealthKey) else {
            return errorOutcome(
                tool: call.name,
                message: "Enable detailed Apple Health sharing in Coach Settings."
            )
        }
        guard
            health.canRefreshAppleHealth,
            let source = health.dataSource as? AppleHealthKitDataSource
        else { return errorOutcome(tool: call.name, message: "Connect Apple Health in Health Settings.") }
        let days = min(30, max(1, call.arguments["days"]?.intValue ?? 7))
        let now = health.now()
        let start = health.calendar.date(byAdding: .day, value: -days, to: health.currentDayStart) ?? now
        let identifiers = [
            "HKQuantityTypeIdentifierBasalEnergyBurned", "HKQuantityTypeIdentifierOxygenSaturation",
            "HKQuantityTypeIdentifierRespiratoryRate", "HKQuantityTypeIdentifierVO2Max",
            "HKQuantityTypeIdentifierAppleSleepingWristTemperature",
        ]
        let fetched = await withTaskGroup(of: (String, BYOKJSONValue).self) { group in
            for id in identifiers {
                group.addTask { await (id, Self.recoverySeries(source, id: id, start: start, end: now)) }
            }
            var output: [String: BYOKJSONValue] = [:]
            for await (id, result) in group {
                output[id] = result
            }
            return output
        }
        guard health.canRefreshAppleHealth, !Task.isCancelled else {
            return errorOutcome(tool: call.name, message: "Apple Health is no longer available.")
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "timezone": .string(health.calendar.timeZone.identifier),
                "series": .object(fetched),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Read recovery metrics", detail: "\(days) days"
            )
        )
    }

    nonisolated static func recoverySeries(
        _ source: AppleHealthKitDataSource, id: String, start: Date, end: Date
    ) async -> BYOKJSONValue {
        do {
            let result = try await source.fetchCoachSamples(type: id, from: start, to: end, limit: 30)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            return try .object([
                "samples": JSONDecoder().decode(BYOKJSONValue.self, from: encoder.encode(result.samples)),
                "has_more": .bool(result.hasMore),
                "latest_sample_ended_at": result.samples.map(\.end).max()
                    .map { .string($0.ISO8601Format()) } ?? .null,
            ])
        } catch { return .object(["error": .string("This metric is unavailable.")]) }
    }
}
