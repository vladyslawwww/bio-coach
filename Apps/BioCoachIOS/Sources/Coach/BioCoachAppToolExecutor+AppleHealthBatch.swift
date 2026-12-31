import BioCoachCoach
import BioCoachDomain
import BioCoachSync

extension BioCoachAppToolExecutor {
    func readAppleHealthSampleBatch(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let availabilityOnly = call.arguments["availability_only"]?.boolValue == true
        guard call.arguments["types"] != nil || availabilityOnly else {
            return await readAppleHealthSamples(call)
        }
        let supplied = call.arguments["types"]?.arrayValue ?? [call.arguments["type"] ?? .null]
        let types = supplied.compactMap(\.stringValue)
        guard
            call.arguments["types"] == nil || call.arguments["type"] == nil,
            (1 ... 6).contains(supplied.count), supplied.count == types.count,
            types.allSatisfy(AppleHealthKitDataSource.coachSampleIdentifiers.contains)
        else {
            return errorOutcome(tool: call.name, message: "Supply one to six valid Apple Health identifiers.")
        }
        var results: [String: BYOKJSONValue] = [:]
        for type in Set(types) {
            var arguments = call.arguments
            arguments["type"] = .string(type)
            if availabilityOnly {
                arguments["limit"] = .number(1)
            }
            let outcome = await readAppleHealthSamples(
                BYOKToolCall(id: call.id, name: call.name, arguments: arguments)
            )
            results[type] = availabilityOnly ? appleHealthAvailability(outcome.output) : outcome.output
        }
        return BYOKToolExecutionOutcome(
            output: .object(["by_type": .object(results)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Checked Apple Health types", detail: "\(results.count) types"
            )
        )
    }

    private func appleHealthAvailability(_ output: BYOKJSONValue) -> BYOKJSONValue {
        guard let fields = output.objectValue else { return .string("unavailable") }
        if fields["error"] != nil {
            return .string("unavailable")
        }
        let hasRecords = ["samples", "days", "medications"].contains {
            fields[$0]?.arrayValue?.isEmpty == false
        } || fields["characteristic"]?.objectValue?.isEmpty == false
        return .string(hasRecords ? "readable_records" : "no_readable_records")
    }
}
