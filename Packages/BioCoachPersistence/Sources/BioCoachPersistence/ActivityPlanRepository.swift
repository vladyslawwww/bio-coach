public import BioCoachDomain
public import Foundation

public enum ActivityPlanConflict: Error, Sendable {
    case invalidDuration
    case overlapsExistingPlan
    case staleUndo
    case emptyReason
}

/// Local activity storage. The nil-file configuration is isolated to a single test or preview.
public actor ActivityPlanRepository {
    struct Archive: Codable {
        let plans: [PlannedActivityBlock]
        let changes: [ActivityPlanChange]
        let matches: [ActivityMatch]

        private enum CodingKeys: String, CodingKey { case plans, changes, matches }

        init(plans: [PlannedActivityBlock], changes: [ActivityPlanChange], matches: [ActivityMatch] = []) {
            self.plans = plans
            self.changes = changes
            self.matches = matches
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            plans = try container.decode([PlannedActivityBlock].self, forKey: .plans)
            changes = try container.decode([ActivityPlanChange].self, forKey: .changes)
            matches = try container.decodeIfPresent([ActivityMatch].self, forKey: .matches) ?? []
        }
    }

    private let file: URL?
    private var memory: [PlannedActivityBlock] = []
    private var memoryChanges: [ActivityPlanChange] = []
    private var memoryMatches: [ActivityMatch] = []

    public init(
        file: URL?,
        initialPlans: [PlannedActivityBlock] = [],
        initialChanges: [ActivityPlanChange] = []
    ) {
        self.file = file
        memory = initialPlans
        memoryChanges = initialChanges
    }

    public static var local: ActivityPlanRepository {
        ActivityPlanRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/activity-plans.json")
        )
    }

    public func fetchAll() throws -> [PlannedActivityBlock] {
        try read().plans
    }

    public func fetchChanges() throws -> [ActivityPlanChange] {
        try read().changes
    }

    public func fetchMatches() throws -> [ActivityMatch] {
        try read().matches
    }

    public func saveMatches(_ matches: [ActivityMatch]) throws {
        let archive = try read()
        try write(archive.plans, changes: archive.changes, matches: matches)
    }

    public func insert(_ plan: PlannedActivityBlock) throws {
        guard plan.startDate < plan.endDate else { throw ActivityPlanConflict.invalidDuration }
        let plans = try fetchAll()
        guard !plans.contains(where: {
            $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
        }) else {
            throw ActivityPlanConflict.overlapsExistingPlan
        }
        let updated = plans.filter { $0.id != plan.id } + [plan]
        try write(
            updated.sorted { $0.startDate < $1.startDate },
            changes: fetchChanges(),
            matches: fetchMatches()
        )
    }

    public func delete(id: UUID) throws {
        try write(fetchAll().filter { $0.id != id }, changes: fetchChanges(), matches: fetchMatches())
    }

    @discardableResult
    public func apply(_ change: ActivityPlanChange) throws -> ActivityPlanChange {
        guard !change.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ActivityPlanConflict.emptyReason
        }
        let plans = try fetchAll()
        guard plans.first(where: { $0.id == change.planID }) == change.before else {
            throw ActivityPlanConflict.staleUndo
        }
        if let after = change.after {
            guard after.id == change.planID, after.startDate < after.endDate else {
                throw ActivityPlanConflict.invalidDuration
            }
            try validateNoOverlap(after, plans: plans)
        }
        let updated = plans.filter { $0.id != change.planID } + (change.after.map { [$0] } ?? [])
        try write(
            updated.sorted { $0.startDate < $1.startDate },
            changes: fetchChanges() + [change],
            matches: fetchMatches()
        )
        return change
    }

    @discardableResult
    public func undo(changeID: UUID, changedAt: Date, undoID: UUID = UUID()) throws -> ActivityPlanChange {
        try undo(changeID: changeID, changedAt: changedAt, undoID: undoID, restoring: nil)
    }

    @discardableResult
    public func undo(
        changeID: UUID,
        changedAt: Date,
        undoID: UUID = UUID(),
        restoring restoredPlan: PlannedActivityBlock?
    ) throws -> ActivityPlanChange {
        let archive = try read()
        guard let change = archive.changes.last, change.id == changeID, change.canUndo else {
            throw ActivityPlanConflict.staleUndo
        }
        let current = archive.plans.first(where: { $0.id == change.planID })
        guard current == change.after else { throw ActivityPlanConflict.staleUndo }
        let plan = restoredPlan ?? change.before
        guard plan.id == change.before.id, plan.withCalendarLink(
            eventId: change.before.calendarEventId,
            calendarId: change.before.targetCalendarId
        ) == change.before else {
            throw ActivityPlanConflict.staleUndo
        }
        try validateNoOverlap(plan, plans: archive.plans)
        let restored = archive.plans.filter { $0.id != change.planID } + [plan]
        let reversal = ActivityPlanChange(
            id: undoID,
            planID: change.planID,
            before: plan,
            after: plan,
            reason: "Undid change: \(change.reason)",
            changedAt: changedAt,
            undoesChangeID: change.id
        )
        try write(
            restored.sorted { $0.startDate < $1.startDate },
            changes: archive.changes + [reversal],
            matches: archive.matches
        )
        return reversal
    }

    private func validateNoOverlap(_ plan: PlannedActivityBlock, plans: [PlannedActivityBlock]) throws {
        guard !plans.contains(where: {
            $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
        }) else {
            throw ActivityPlanConflict.overlapsExistingPlan
        }
    }

    func read() throws -> Archive {
        guard let file else {
            return Archive(plans: memory, changes: memoryChanges, matches: memoryMatches)
        }
        do {
            let data = try Data(contentsOf: file)
            do {
                return try JSONDecoder().decode(Archive.self, from: data)
            } catch DecodingError.typeMismatch {
                return try Archive(
                    plans: JSONDecoder().decode([PlannedActivityBlock].self, from: data),
                    changes: []
                )
            }
        } catch CocoaError.fileReadNoSuchFile {
            return Archive(plans: [], changes: [])
        }
    }

    func write(
        _ plans: [PlannedActivityBlock],
        changes: [ActivityPlanChange],
        matches: [ActivityMatch]
    ) throws {
        guard let file else {
            memory = plans
            memoryChanges = changes
            memoryMatches = matches
            return
        }
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(Archive(plans: plans, changes: changes, matches: matches)).write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }
}
