import Foundation
import SpindleClew
import SpindleDomain
import SpindlePersistence

extension SpindleAppToolExecutor {
    func parseHealthRecord(
        _ args: [String: BYOKJSONValue], id: UUID, prior: ClewHealthRecord?
    ) throws -> ClewHealthRecord {
        guard
            let name = gymText(args["name"]),
            let category = args["category"]?.stringValue.flatMap(ClewHealthRecord.Category.init(rawValue:)),
            let recorded = args["at"].map({ appleHealthDate($0.stringValue) }) ?? prior?.recordedAt ?? health
                .now(),
            recorded <= health.now(),
            let movements = gymList(args["restricted_movements"]),
            let triggers = gymList(args["pain_triggers"])
        else { throw DomainValidationError.invalidClewHealthRecord }
        let review = args["review_at"].map { appleHealthDate($0.stringValue) } ?? prior?.nextReview
        guard args["review_at"] == nil || review != nil
        else { throw DomainValidationError.invalidClewHealthRecord }
        return try ClewHealthRecord(
            id: id,
            category: category,
            name: name,
            recordedAt: recorded,
            quantity: healthRecordQuantity(args, prior: prior?.quantity),
            notes: gymText(args["notes"]) ?? prior?.notes,
            relatedMovements: args["restricted_movements"] == nil ? prior?.relatedMovements ?? [] : movements,
            triggers: args["pain_triggers"] == nil ? prior?.triggers ?? [] : triggers,
            phase: gymText(args["phase"]) ?? prior?.phase,
            adherence: healthRecordAdherence(args, prior: prior?.adherence),
            baseline: healthRecordQuantity(args, prior: prior?.baseline, isBaseline: true),
            nextReview: review
        )
    }

    func healthRecordQuantity(
        _ args: [String: BYOKJSONValue], prior: ClewHealthRecord.Quantity?, isBaseline: Bool = false
    ) throws -> ClewHealthRecord.Quantity? {
        let valueKey = isBaseline ? "baseline_value" : "value"
        let unitKey = isBaseline ? "baseline_unit" : "unit"
        guard args[valueKey] != nil || args[unitKey] != nil else { return prior }
        guard
            let value = args[valueKey]?.doubleValue ?? prior?.value,
            let unit = gymText(args[unitKey]) ?? prior?.unit
        else { throw DomainValidationError.invalidClewHealthRecord }
        return try ClewHealthRecord.Quantity(
            value: value,
            unit: unit,
            lowerReference: isBaseline ? nil : args["lower_reference"]?.doubleValue ?? prior?.lowerReference,
            upperReference: isBaseline ? nil : args["upper_reference"]?.doubleValue ?? prior?.upperReference
        )
    }

    func healthRecordAdherence(
        _ args: [String: BYOKJSONValue], prior: ClewHealthRecord.Adherence?
    ) throws -> ClewHealthRecord.Adherence? {
        guard args["completed"] != nil || args["planned"] != nil else { return prior }
        guard
            let completed = args["completed"]?.intValue ?? prior?.completed,
            let planned = args["planned"]?.intValue ?? prior?.planned
        else { throw DomainValidationError.invalidClewHealthRecord }
        return try ClewHealthRecord.Adherence(completed: completed, planned: planned)
    }
}
