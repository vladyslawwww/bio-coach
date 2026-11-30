public import BioCoachDomain
public import Foundation

/// Stores CSV totals separately from manual check-ins and Apple Health data.
public actor ImportedNutritionRepository {
    private struct History: Codable {
        var current: [String: DailyHealthSnapshot] = [:]
        var previous: [String: DailyHealthSnapshot]?
        var agreement: NutritionTargetAgreement?
        var reviewedDayIDs: Set<String> = []
        var lockedTargets: [String: NutritionDailyTarget] = [:]

        private enum CodingKeys: String, CodingKey {
            case current, previous, agreement, reviewedDayIDs, lockedTargets
        }

        init(
            current: [String: DailyHealthSnapshot] = [:],
            previous: [String: DailyHealthSnapshot]? = nil,
            agreement: NutritionTargetAgreement? = nil,
            reviewedDayIDs: Set<String> = [],
            lockedTargets: [String: NutritionDailyTarget] = [:]
        ) {
            self.current = current
            self.previous = previous
            self.agreement = agreement
            self.reviewedDayIDs = reviewedDayIDs
            self.lockedTargets = lockedTargets
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            current = try values.decodeIfPresent([String: DailyHealthSnapshot].self, forKey: .current) ?? [:]
            previous = try values.decodeIfPresent([String: DailyHealthSnapshot].self, forKey: .previous)
            agreement = try values.decodeIfPresent(NutritionTargetAgreement.self, forKey: .agreement)
            reviewedDayIDs = try values.decodeIfPresent(Set<String>.self, forKey: .reviewedDayIDs) ?? []
            lockedTargets = try values.decodeIfPresent(
                [String: NutritionDailyTarget].self,
                forKey: .lockedTargets
            ) ?? [:]
        }
    }

    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func fetchAll() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        return sorted(history.current)
    }

    public func replace(with snapshots: [DailyHealthSnapshot]) throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        var updated = history.current
        for snapshot in snapshots where snapshot.nutrition?.source == .fitatuImport {
            updated[snapshot.id] = preservingPriorTarget(for: snapshot, prior: updated[snapshot.id])
        }
        if updated != history.current {
            try JSONFileStorage.write(History(
                current: updated,
                previous: history.current,
                agreement: history.agreement,
                reviewedDayIDs: history.reviewedDayIDs,
                lockedTargets: history.lockedTargets
            ), to: file)
        }
        return sorted(updated)
    }

    /// Removes all retained Fitatu imports. Separate from disconnecting Fitatu; never removes other sources.
    public func removeAll() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        if history.current.isEmpty {
            return []
        }
        try JSONFileStorage.write(History(
            current: [:],
            previous: history.current,
            agreement: history.agreement,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ), to: file)
        return []
    }

    public func undo() throws -> [DailyHealthSnapshot] {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        guard let previous = history.previous else {
            return sorted(history.current)
        }
        try JSONFileStorage.write(History(
            current: previous,
            agreement: history.agreement,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ), to: file)
        return sorted(previous)
    }

    public func loadTargetAgreement() throws -> NutritionTargetAgreement? {
        try JSONFileStorage.read(History.self, from: file, default: History()).agreement
    }

    public func saveTargetAgreement(_ agreement: NutritionTargetAgreement?) throws {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        try JSONFileStorage.write(History(
            current: history.current,
            previous: history.previous,
            agreement: agreement,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ), to: file)
    }

    public func reviewedDayIDs() throws -> Set<String> {
        try JSONFileStorage.read(History.self, from: file, default: History()).reviewedDayIDs
    }

    public func reviewDay(id: String, target: NutritionDailyTarget? = nil) throws -> Set<String> {
        let history = try JSONFileStorage.read(History.self, from: file, default: History())
        var reviewed = history.reviewedDayIDs
        reviewed.insert(id)
        var lockedTargets = history.lockedTargets
        if let target {
            lockedTargets[id] = target
        }
        try JSONFileStorage.write(History(
            current: history.current,
            previous: history.previous,
            agreement: history.agreement,
            reviewedDayIDs: reviewed,
            lockedTargets: lockedTargets
        ), to: file)
        return reviewed
    }

    public func lockedTargets() throws -> [String: NutritionDailyTarget] {
        try JSONFileStorage.read(History.self, from: file, default: History()).lockedTargets
    }

    private func sorted(_ snapshots: [String: DailyHealthSnapshot]) -> [DailyHealthSnapshot] {
        snapshots.values.sorted { $0.id < $1.id }
    }

    private func preservingPriorTarget(
        for replacement: DailyHealthSnapshot,
        prior: DailyHealthSnapshot?
    ) -> DailyHealthSnapshot {
        guard let priorNutrition = prior?.nutrition, let nutrition = replacement.nutrition else {
            return replacement
        }
        let retainedNutrition = DailyNutrition(
            caloriesKcal: nutrition.caloriesKcal,
            proteinGrams: nutrition.proteinGrams,
            carbsGrams: nutrition.carbsGrams,
            fatGrams: nutrition.fatGrams,
            targetCaloriesKcal: priorNutrition.targetCaloriesKcal,
            targetProteinGrams: priorNutrition.targetProteinGrams,
            source: nutrition.source,
            reportedFields: nutrition.reportedFields
        )
        return DailyHealthSnapshot(
            id: replacement.id,
            day: replacement.day,
            steps: replacement.steps,
            activeEnergyKcal: replacement.activeEnergyKcal,
            nutrition: retainedNutrition,
            hasMeasuredSteps: replacement.hasMeasuredSteps,
            hasMeasuredActiveEnergy: replacement.hasMeasuredActiveEnergy
        )
    }
}
