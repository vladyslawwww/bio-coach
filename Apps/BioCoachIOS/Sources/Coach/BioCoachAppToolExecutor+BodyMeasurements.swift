import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func toolLogBodyWeight(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        var values: [BodyMeasurementKind: Double] = [:]
        for kind in BodyMeasurementKind.allCases {
            guard let argument = args[kind.coachField] else { continue }
            guard let value = argument.doubleValue, kind.accepts(value) else {
                return errorOutcome(tool: "log_body_weight", message: "Invalid \(kind.coachField)")
            }
            values[kind] = value
        }
        guard !values.isEmpty else {
            return errorOutcome(tool: "log_body_weight", message: "Provide at least one body measurement")
        }
        var method: BodyFatTapeMethod?
        if let source = args["tape_method"] {
            var tape = values
            tape[.height] = tape[.height] ?? measurements.snapshot.selectedTrend(for: .height).last?.value
            guard
                let requested = source.stringValue.flatMap(BodyFatTapeMethod.init(rawValue:)),
                values[.bodyFatPercent] == nil,
                let estimate = CircumferenceBodyFat.estimate(method: requested, measurements: tape)
            else {
                return errorOutcome(
                    tool: "log_body_weight",
                    message: "Check the tape formula and measurements."
                )
            }
            values[.bodyFatPercent] = estimate
            method = requested
        }
        let entry = MeasurementEntryDraft(
            id: UUID(),
            date: health.now(),
            values: values,
            appleHealthWeight: nil,
            photoIDs: [],
            skippedPhoto: true,
            tapeMethod: method
        )
        guard await measurements.saveCheckIn(entry) else {
            return errorOutcome(tool: "log_body_weight", message: "Could not save body metrics")
        }
        return bodyMeasurementOutcome(for: entry)
    }

    func bodyMeasurementOutcome(for entry: MeasurementEntryDraft) -> BYOKToolExecutionOutcome {
        let summary = BodyMeasurementKind.allCases.filter { entry.values[$0] != nil }
            .map(\.displayName).joined(separator: ", ")
        let savedReadings = measurements.snapshot.checkIns
            .first(where: { $0.id == entry.id })?.readings ?? []
        let pinnedWaistID = UserDefaults.standard.string(forKey: WaistComparisonPreference.readingIDKey)
        let newWaist = savedReadings.first { $0.kind == .waist }
        let olderWaistStillPinned = newWaist != nil && pinnedWaistID.map {
            !$0.isEmpty && $0 != newWaist?.id.uuidString
        } == true
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "check_in_id": .string(entry.id.uuidString),
                "readings": .array(savedReadings.map { reading in
                    .object([
                        "id": .string(reading.id.uuidString),
                        "kind": .string(reading.kind.rawValue),
                        "value": .number(reading.value),
                        "unit": .string(reading.kind.unit),
                        "tape_method": reading.tapeMethod.map { .string($0.rawValue) } ?? .null,
                    ])
                }),
                "older_waist_reading_still_pinned": .bool(olderWaistStillPinned),
                "data_quality_flags": .array(bodyDataQualityFlags(measurements.snapshot)
                    .map(BYOKJSONValue.string)),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_body_weight",
                title: "Logged body metrics",
                detail: summary,
                isMutation: true,
                undoPayload: "delete_measurement:\(entry.id.uuidString)"
            )
        )
    }
}
