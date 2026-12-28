import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func copy(
        _ value: TrainingPlanSnapshot,
        venuePreferences: TrainingVenuePreferences?
    ) -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: value.lastSessionID,
            historyRevision: value.historyRevision,
            feedback: value.feedback,
            recommendation: value.recommendation,
            isSuggestionKept: value.isSuggestionKept,
            monthlyFee: value.monthlyFee,
            venuePreferences: venuePreferences,
            pendingConcern: value.pendingConcern,
            concernDecision: value.concernDecision,
            concernDecisionDate: value.concernDecisionDate,
            coachingTrial: value.coachingTrial,
            goalConfiguration: value.goalConfiguration,
            goalStrategyState: value.goalStrategyState
        )
    }

    func emptyTrainingPlan() -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: nil,
            historyRevision: nil,
            feedback: .neutral,
            recommendation: nil,
            isSuggestionKept: false,
            monthlyFee: 0
        )
    }

    func portablePlan(_ plan: PlannedActivityBlock) -> PlannedActivityBlock {
        PlannedActivityBlock(
            id: plan.id,
            activityKind: plan.activityKind,
            startDate: plan.startDate,
            endDate: plan.endDate,
            createdAt: plan.createdAt,
            customCommitmentID: plan.customCommitmentID,
            customTitle: plan.customTitle,
            customCriteria: plan.customCriteria,
            customAvailabilityStartMinute: plan.customAvailabilityStartMinute,
            customAvailabilityEndMinute: plan.customAvailabilityEndMinute
        )
    }

    func portableMachine(_ machine: GymMachineProfile) -> GymMachineProfile {
        GymMachineProfile(
            id: machine.id,
            name: machine.name,
            description: machine.description,
            exerciseName: machine.exerciseName,
            exerciseID: machine.exerciseID,
            movementGroup: machine.movementGroup
        )
    }

    func portablePlanChange(_ change: ActivityPlanChange) -> ActivityPlanChange {
        ActivityPlanChange(
            id: change.id,
            planID: change.planID,
            before: portablePlan(change.before),
            after: change.after.map(portablePlan),
            reason: change.reason,
            changedAt: change.changedAt,
            undoesChangeID: change.undoesChangeID
        )
    }

    func portableVenue(_ venue: TrainingVenueProfile) -> TrainingVenueProfile {
        TrainingVenueProfile(
            id: venue.id,
            name: venue.name,
            equipment: venue.equipment,
            equipmentCategory: venue.equipmentCategory,
            machines: [],
            swapPreferences: venue.swapPreferences ?? []
        )
    }

    func record(
        _ id: String,
        _ category: PortableBackup.Category,
        revision: Int,
        updatedAt: Date,
        payload: some Encodable,
        photos: [PortableBackup.PhotoClass: Data] = [:]
    ) throws -> PortableBackup.Record {
        let data = try Self.encoder.encode(payload)
        return try PortableBackup.Record(
            id: id,
            category: category,
            revision: revision,
            updatedAt: updatedAt,
            fields: ["payload": data.base64EncodedString()],
            photos: photos
        )
    }

    func decode<T: Decodable>(_ record: PortableBackup.Record, as type: T.Type) throws -> T {
        guard let encoded = record.fields["payload"], let data = Data(base64Encoded: encoded) else {
            throw PortableBackupError.invalidRecord
        }
        return try Self.decoder.decode(type, from: data)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func key(_ record: PortableBackup.Record) -> String {
        "\(record.category.rawValue):\(record.id)"
    }

    static func importOrder(_ left: PortableBackup.Record, _ right: PortableBackup.Record) -> Bool {
        let leftPriority = importPriority(left)
        let rightPriority = importPriority(right)
        return leftPriority == rightPriority ? key(left) < key(right) : leftPriority < rightPriority
    }

    static func importPriority(_ record: PortableBackup.Record) -> Int {
        switch record.category {
        case .profile: 0
        case .settings: record.id == "active-supplement-schedule" ? 2 : 1
        case .gyms: 3
        case .equipment: record.id.hasPrefix("machine-photo:") ? 5 : 4
        case .exercises: 6
        case .plans: record.id.hasPrefix("change:") ? 8 : 7
        case .logs:
            if record.id.hasPrefix("measurement-selection:") {
                11
            } else if record.id.hasPrefix("progress-photo:") {
                10
            } else if record.id.hasPrefix("measurement:") {
                9
            } else {
                8
            }
        }
    }

    static func revision(_ date: Date) -> Int {
        let seconds = date.timeIntervalSince1970
        guard seconds.isFinite else { return 0 }
        return Int(min(9_000_000_000_000_000_000, max(0, seconds)))
    }
}
