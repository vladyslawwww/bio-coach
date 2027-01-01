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
        try insert([plan])
    }

    /// Saves several plans at once, so plans that swap places never collide halfway.
    public func insert(_ plans: [PlannedActivityBlock]) throws {
        let all = try merging(plans)
        for plan in plans {
            let overlaps = all.contains {
                $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
            }
            guard !overlaps else { throw ActivityPlanConflict.overlapsExistingPlan }
        }
        try write(all)
    }

    /// Takes over what the user did in their calendar app, where workouts may overlap.
    public func follow(moved: [PlannedActivityBlock], deleted: Set<UUID>) throws {
        try write(merging(moved).filter { !deleted.contains($0.id) })
    }

    public func delete(id: UUID) throws {
        try write(fetchAll().filter { $0.id != id })
    }

    private func merging(_ plans: [PlannedActivityBlock]) throws -> [PlannedActivityBlock] {
        guard plans.allSatisfy({ $0.startDate < $0.endDate }) else {
            throw ActivityPlanConflict.invalidDuration
        }
        let ids = Set(plans.map(\.id))
        return try (fetchAll().filter { !ids.contains($0.id) } + plans)
            .sorted { $0.startDate < $1.startDate }
    }

    private func write(_ plans: [PlannedActivityBlock]) throws {
        guard let file else {
            memory = plans
            return
        }
        try JSONFileStorage.write(Archive(plans: plans), to: file)
    }
}
