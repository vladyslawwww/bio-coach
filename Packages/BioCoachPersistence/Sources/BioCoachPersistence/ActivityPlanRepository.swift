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
    private struct Archive: Codable {
        let plans: [PlannedActivityBlock]
        let changes: [ActivityPlanChange]
    }

    private let file: URL?
    private var memory: [PlannedActivityBlock] = []
    private var memoryChanges: [ActivityPlanChange] = []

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

    public func insert(_ plan: PlannedActivityBlock) throws {
        guard plan.startDate < plan.endDate else { throw ActivityPlanConflict.invalidDuration }
        let plans = try fetchAll()
        guard !plans.contains(where: {
            $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
        }) else {
            throw ActivityPlanConflict.overlapsExistingPlan
        }
        let updated = plans.filter { $0.id != plan.id } + [plan]
        try write(updated.sorted { $0.startDate < $1.startDate }, changes: fetchChanges())
    }

    public func delete(id: UUID) throws {
        try write(fetchAll().filter { $0.id != id }, changes: fetchChanges())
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
        try write(updated.sorted { $0.startDate < $1.startDate }, changes: fetchChanges() + [change])
        return change
    }

    @discardableResult
    public func undo(changeID: UUID, changedAt: Date, undoID: UUID = UUID()) throws -> ActivityPlanChange {
        let archive = try read()
        guard let change = archive.changes.last, change.id == changeID, change.canUndo else {
            throw ActivityPlanConflict.staleUndo
        }
        let current = archive.plans.first(where: { $0.id == change.planID })
        guard current == change.after else { throw ActivityPlanConflict.staleUndo }
        try validateNoOverlap(change.before, plans: archive.plans)
        let restored = archive.plans.filter { $0.id != change.planID } + [change.before]
        let reversal = ActivityPlanChange(
            id: undoID,
            planID: change.planID,
            before: change.before,
            after: change.before,
            reason: "Undid change: \(change.reason)",
            changedAt: changedAt,
            undoesChangeID: change.id
        )
        try write(restored.sorted { $0.startDate < $1.startDate }, changes: archive.changes + [reversal])
        return reversal
    }

    private func validateNoOverlap(_ plan: PlannedActivityBlock, plans: [PlannedActivityBlock]) throws {
        guard !plans.contains(where: {
            $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
        }) else {
            throw ActivityPlanConflict.overlapsExistingPlan
        }
    }

    private func read() throws -> (plans: [PlannedActivityBlock], changes: [ActivityPlanChange]) {
        guard let file else { return (memory, memoryChanges) }
        do {
            let data = try Data(contentsOf: file)
            do {
                let archive = try JSONDecoder().decode(Archive.self, from: data)
                return (archive.plans, archive.changes)
            } catch DecodingError.typeMismatch {
                return try (JSONDecoder().decode([PlannedActivityBlock].self, from: data), [])
            }
        } catch CocoaError.fileReadNoSuchFile {
            return ([], [])
        }
    }

    private func write(_ plans: [PlannedActivityBlock], changes: [ActivityPlanChange]) throws {
        guard let file else {
            memory = plans
            memoryChanges = changes
            return
        }
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(Archive(plans: plans, changes: changes)).write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }
}
