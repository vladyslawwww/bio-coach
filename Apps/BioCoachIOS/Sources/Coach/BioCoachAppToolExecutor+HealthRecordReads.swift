import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func readHealthRecords(
        _ call: BYOKToolCall,
        records: [CoachHealthRecord]
    ) -> BYOKToolExecutionOutcome {
        let args = call.arguments
        let category = args["category"]?.stringValue.flatMap(CoachHealthRecord.Category.init(rawValue:))
        let name = args["name"]?.stringValue
        let limit = min(100, max(1, args["limit"]?.intValue ?? 30))
        let items = records.filter { item in
            (category == nil || item.category == category)
                && (name.map { item.name.localizedCaseInsensitiveContains($0) } ?? true)
        }.sorted { $0.recordedAt > $1.recordedAt }.prefix(limit)
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(Array(items))
            let adherence = Dictionary(uniqueKeysWithValues: items.compactMap { item in
                item.adherence.map { (item.id.uuidString, BYOKJSONValue.number($0.rate)) }
            })
            return try BYOKToolExecutionOutcome(
                output: .object([
                    "records": JSONDecoder().decode(BYOKJSONValue.self, from: data),
                    "adherence_rate_by_id": .object(adherence),
                    "source": .string("manualEntry"),
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Read local health records",
                    detail: ""
                )
            )
        } catch { return errorOutcome(tool: call.name, message: "Could not read the health records.") }
    }
}
