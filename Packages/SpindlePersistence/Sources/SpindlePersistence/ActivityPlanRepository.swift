public import Foundation
public import SpindleDomain

public enum ActivityPlanConflict: Error, Sendable {
    case invalidDuration
    case overlapsExistingPlan
}

/// Local activity storage. The nil-file configuration is isolated to a single test or preview.
public actor ActivityPlanRepository {
    private struct Archive: Codable {
        let plans: [PlannedActivityBlock]
    }

    private let file: URL?
    private var memory: [PlannedActivityBlock] = []

    public init(file: URL?) {
        self.file = file
    }

    public static var local: ActivityPlanRepository {
        ActivityPlanRepository(
            file: URL.applicationSupportDirectory.appending(path: "Spindle/activity-plans.json")
        )
    }

    public func fetchAll() throws -> [PlannedActivityBlock] {
        guard let file else { return memory }
        do {
            return try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file)).plans
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    public func insert(_ plan: PlannedActivityBlock) throws {
        guard plan.startDate < plan.endDate else { throw ActivityPlanConflict.invalidDuration }
        let others = try fetchAll().filter { $0.id != plan.id }
        guard !others.contains(where: { $0.startDate < plan.endDate && $0.endDate > plan.startDate }) else {
            throw ActivityPlanConflict.overlapsExistingPlan
        }
        try write((others + [plan]).sorted { $0.startDate < $1.startDate })
    }

    public func delete(id: UUID) throws {
        try write(fetchAll().filter { $0.id != id })
    }

    private func write(_ plans: [PlannedActivityBlock]) throws {
        guard let file else {
            memory = plans
            return
        }
        try JSONFileStorage.write(Archive(plans: plans), to: file)
    }
}
