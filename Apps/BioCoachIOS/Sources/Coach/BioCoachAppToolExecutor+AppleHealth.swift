import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachToolCatalog {
    static let appleHealthReadTools = [
        tool(
            "get_apple_health_types",
            "Find Apple Health sample identifiers, including metrics without a Bio-Coach screen.",
            props: ["search": prop("string", "Optional part of the Apple Health identifier, e.g. oxygen")]
        ),
        tool(
            "get_apple_health_samples",
            "Read recent, per-source Apple Health samples straight from HealthKit. Requires user approval. "
                + "Use get_apple_health_types for the identifier. Raw overlapping samples can double count.",
            props: [
                "type": prop("string", "Exact identifier returned by get_apple_health_types"),
                "start": prop(
                    "string",
                    "Optional inclusive ISO-8601 timestamp or YYYY-MM-DD. Defaults to 7 days before end."
                ),
                "end": prop(
                    "string",
                    "Optional exclusive ISO-8601 timestamp or YYYY-MM-DD. Defaults to now."
                ),
                "limit": prop("integer", "Maximum sample count, 1 to 100. Defaults to 30."),
            ],
            required: ["type"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    func listAppleHealthTypes(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        let search = call.arguments["search"]?.stringValue?
            .filter { $0.isLetter || $0.isNumber } ?? ""
        let types = AppleHealthKitDataSource.coachSampleIdentifiers.filter {
            search.isEmpty || $0.localizedCaseInsensitiveContains(search)
        }
        return BYOKToolExecutionOutcome(
            output: .object(["types": .array(types.map { .string($0) })]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Listed Apple Health types", detail: "\(types.count) types"
            )
        )
    }

    func readAppleHealthSamples(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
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
        guard await approve(request.approvalMessage) else {
            return errorOutcome(tool: call.name, message: "Apple Health sharing was declined. Do not retry.")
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
                actionRecord: CoachToolActionRecord(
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
            let fields = try await source.fetchCoachCharacteristic(type: type)
            return (["characteristic": .object(fields.mapValues { .number(Double($0)) })], type)
        }
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        if type == AppleHealthKitDataSource.coachActivitySummaryIdentifier {
            let result = try await source.fetchCoachActivitySummary(
                from: request.start, to: request.end, limit: request.limit
            )
            let data = try encoder.encode(result.days)
            return try ([
                "days": decoder.decode(BYOKJSONValue.self, from: data),
                "has_more": .bool(result.hasMore),
            ], "\(result.days.count) activity summaries")
        }
        if #available(iOS 26.0, *), request.isMedicationList {
            let medications = try await source.fetchCoachMedications()
            let data = try encoder.encode(medications)
            return try (
                ["medications": decoder.decode(BYOKJSONValue.self, from: data)],
                "\(medications.count) medications"
            )
        }
        let result = try await source.fetchCoachSamples(
            type: type, from: request.start, to: request.end, limit: request.limit
        )
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(result.samples)
        let note = if result.samples.isEmpty {
            "No readable samples in this interval. Apple Health does not disclose read denials."
        } else {
            "Sources may overlap. Percent uses fractions (0.25 = 25%). Narrow dates if has_more is true."
        }
        return try ([
            "samples": decoder.decode(BYOKJSONValue.self, from: data),
            "has_more": .bool(result.hasMore),
            "note": .string(note),
        ], "\(result.samples.count) samples")
    }

    private func appleHealthSampleRequest(_ arguments: [String: BYOKJSONValue]) -> AppleHealthSampleRequest? {
        let end = arguments["end"].map { appleHealthDate($0.stringValue) } ?? health.now()
        guard
            let type = arguments["type"]?.stringValue,
            AppleHealthKitDataSource.coachSampleIdentifiers.contains(type),
            let end
        else { return nil }
        let start = arguments["start"].map { appleHealthDate($0.stringValue) }
            ?? health.calendar.date(byAdding: .day, value: -7, to: end)
        let limit = arguments["limit"].map(\.intValue) ?? 30
        guard let start, start < end, let limit, (1 ... 100).contains(limit) else { return nil }
        return AppleHealthSampleRequest(type: type, start: start, end: end, limit: limit)
    }

    func appleHealthDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) {
            return date
        }
        formatter.formatOptions.insert(.withFractionalSeconds)
        if let date = formatter.date(from: text) {
            return date
        }
        guard
            text.count == 10,
            let day = parseDay(text),
            DailyHealthSnapshot.dayIdentifier(for: day, calendar: health.calendar) == text
        else { return nil }
        return health.calendar.startOfDay(for: day)
    }
}

private struct AppleHealthSampleRequest {
    let type: String
    let start: Date
    let end: Date
    let limit: Int

    var isCharacteristic: Bool {
        AppleHealthKitDataSource.coachCharacteristicIdentifiers.contains(type)
    }

    var isMedicationList: Bool {
        type == AppleHealthKitDataSource.coachMedicationIdentifier
    }

    var approvalMessage: String {
        if isMedicationList {
            return "Share your selected Apple Health medications with your AI provider?\n\n" + type
        }
        if isCharacteristic {
            return "Share this Apple Health characteristic with your AI provider?\n\n" + type
        }
        return "Share up to \(limit) Apple Health samples with your AI provider?\n\n"
            + "\(type)\n\(start.ISO8601Format()) through \(end.ISO8601Format())"
    }
}
