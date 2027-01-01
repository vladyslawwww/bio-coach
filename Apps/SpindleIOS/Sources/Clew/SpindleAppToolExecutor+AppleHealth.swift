import Foundation
import SpindleClew
import SpindleDomain
import SpindleSync

extension SpindleToolCatalog {
    static let appleHealthReadTools = [
        tool(
            "get_apple_health_types",
            "Find Apple Health sample identifiers, including metrics without a Spindle screen.",
            props: ["search": prop("string", "Optional part of the Apple Health identifier, e.g. oxygen")]
        ),
        tool(
            "get_apple_health_samples",
            "Read recent, per-source Apple Health samples straight from HealthKit. "
                + "Records Spindle wrote are left out: read those with their own tools. "
                + "Use get_apple_health_types for the identifier. Raw overlapping samples can double count.",
            props: [
                "type": prop("string", "One identifier returned by get_apple_health_types"),
                "types": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "description": .string("Up to six identifiers. Supply either type or types."),
                ]),
                "availability_only": prop(
                    "boolean",
                    "Check for readable records without returning their values."
                ),
                "start": prop(
                    "string",
                    "Optional inclusive ISO-8601 timestamp or YYYY-MM-DD. Defaults to 7 days before end."
                ),
                "end": prop(
                    "string",
                    "Optional exclusive ISO-8601 timestamp or YYYY-MM-DD. Defaults to now."
                ),
                "limit": prop("integer", "Maximum sample count, 1 to 100. Defaults to 30."),
            ]
        ),
    ]
}

extension SpindleAppToolExecutor {
    func listAppleHealthTypes(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        let search = call.arguments["search"]?.stringValue?
            .filter { $0.isLetter || $0.isNumber } ?? ""
        let types = AppleHealthKitDataSource.clewSampleIdentifiers.filter {
            search.isEmpty || $0.localizedCaseInsensitiveContains(search)
        }
        return BYOKToolExecutionOutcome(
            output: .object(["types": .array(types.map { .string($0) })]),
            actionRecord: ClewToolActionRecord(
                toolName: call.name, title: "Listed Apple Health types", detail: "\(types.count) types"
            )
        )
    }

    func readAppleHealthSamples(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard !reviewOnly, UserDefaults.standard.bool(forKey: ClewCalendarPreferences.rawHealthKey) else {
            return errorOutcome(
                tool: call.name,
                message: "Enable detailed Apple Health sharing in Clew Settings."
            )
        }
        guard
            !reviewOnly,
            health.canRefreshAppleHealth,
            let source = health.dataSource as? AppleHealthKitDataSource
        else {
            return errorOutcome(
                tool: call.name,
                message: "Apple Health samples are unavailable in this session."
            )
        }
        guard let request = appleHealthSampleRequest(call.arguments) else {
            return errorOutcome(
                tool: call.name,
                message: "Use a type from get_apple_health_types, valid dates, and a limit between 1 and 100."
            )
        }
        guard health.canRefreshAppleHealth, !Task.isCancelled else {
            return errorOutcome(tool: call.name, message: "Apple Health sharing is no longer available.")
        }
        do {
            let (fields, detail) = try await appleHealthData(source: source, request: request)
            guard health.canRefreshAppleHealth, !Task.isCancelled else {
                return errorOutcome(tool: call.name, message: "Apple Health sharing is no longer available.")
            }
            var output = fields
            output["type"] = .string(request.type)
            return BYOKToolExecutionOutcome(
                output: .object(output),
                actionRecord: ClewToolActionRecord(
                    toolName: call.name, title: "Read Apple Health data", detail: detail
                )
            )
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "Apple Health could not read this type. Check its permissions and try again."
            )
        }
    }

    private func appleHealthData(
        source: AppleHealthKitDataSource,
        request: AppleHealthSampleRequest
    ) async throws -> ([String: BYOKJSONValue], String) {
        let type = request.type
        if request.isCharacteristic {
            let fields = try await source.fetchClewCharacteristic(type: type)
            return (["characteristic": .object(fields.mapValues { .number(Double($0)) })], type)
        }
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        if type == AppleHealthKitDataSource.clewActivitySummaryIdentifier {
            let result = try await source.fetchClewActivitySummary(
                from: request.start, to: request.end, limit: request.limit
            )
            let data = try encoder.encode(result.days)
            return try ([
                "days": decoder.decode(BYOKJSONValue.self, from: data),
                "has_more": .bool(result.hasMore),
            ], "\(result.days.count) activity summaries")
        }
        if #available(iOS 26.0, *), request.isMedicationList {
            let medications = try await source.fetchClewMedications()
            let data = try encoder.encode(medications)
            return try (
                ["medications": decoder.decode(BYOKJSONValue.self, from: data)],
                "\(medications.count) medications"
            )
        }
        return try await encodeClewSamples(source: source, request: request)
    }

    private func encodeClewSamples(
        source: AppleHealthKitDataSource,
        request: AppleHealthSampleRequest
    ) async throws -> ([String: BYOKJSONValue], String) {
        let result = try await source.fetchClewSamples(
            type: request.type, from: request.start, to: request.end, limit: request.limit
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(result.samples)
        let note = if result.samples.isEmpty {
            "No readable samples in this interval. Apple Health does not disclose read denials."
        } else {
            "Sources may overlap. Percent uses fractions (0.25 = 25%). Narrow dates if has_more is true."
        }
        return try ([
            "samples": JSONDecoder().decode(BYOKJSONValue.self, from: data),
            "has_more": .bool(result.hasMore),
            "note": .string(note),
        ], "\(result.samples.count) samples")
    }
}
