public import BioCoachDomain
public import Foundation

public enum ActivityPlanConflict: Error, Sendable {
    case invalidDuration
    case overlapsExistingPlan
}

/// Local activity storage. The nil-file configuration is isolated to a single test or preview.
public actor ActivityPlanRepository {
    private let file: URL?
    private var memory: [PlannedActivityBlock] = []

    public init(file: URL?) {
        self.file = file
    }

    public func fetchAll() throws -> [PlannedActivityBlock] {
        guard let file else { return memory }
        do {
            return try JSONDecoder().decode([PlannedActivityBlock].self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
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
        try write(updated.sorted { $0.startDate < $1.startDate })
    }

    public func delete(id: UUID) throws {
        try write(fetchAll().filter { $0.id != id })
    }

    private func write(_ plans: [PlannedActivityBlock]) throws {
        guard let file else {
            memory = plans
            return
        }
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(plans).write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }
}
