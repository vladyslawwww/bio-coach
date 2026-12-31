public import BioCoachDomain
public import Foundation

/// Stores CSV totals separately from manual check-ins and Apple Health data.
public actor ImportedNutritionRepository {
    private struct History: Codable {
        var current: [String: DailyHealthSnapshot] = [:]
        var previous: [String: DailyHealthSnapshot]?
        var agreement: NutritionTargetAgreement?
        var dailyGoals: NutritionDailyTarget?
        var reviewedDayIDs: Set<String> = []
        var lockedTargets: [String: NutritionDailyTarget] = [:]

        private enum CodingKeys: String, CodingKey {
            case current, previous, agreement, reviewedDayIDs, lockedTargets, dailyGoals
        }

        init(
            current: [String: DailyHealthSnapshot] = [:],
            previous: [String: DailyHealthSnapshot]? = nil,
            agreement: NutritionTargetAgreement? = nil,
            dailyGoals: NutritionDailyTarget? = nil,
            reviewedDayIDs: Set<String> = [],
            lockedTargets: [String: NutritionDailyTarget] = [:]
        ) {
            self.current = current
            self.previous = previous
            self.agreement = agreement
            self.dailyGoals = dailyGoals
            self.reviewedDayIDs = reviewedDayIDs
            self.lockedTargets = lockedTargets
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            current = try values.decodeIfPresent([String: DailyHealthSnapshot].self, forKey: .current) ?? [:]
            previous = try values.decodeIfPresent([String: DailyHealthSnapshot].self, forKey: .previous)
            agreement = try values.decodeIfPresent(NutritionTargetAgreement.self, forKey: .agreement)
            dailyGoals = try values.decodeIfPresent(NutritionDailyTarget.self, forKey: .dailyGoals)
            reviewedDayIDs = try values.decodeIfPresent(Set<String>.self, forKey: .reviewedDayIDs) ?? []
            lockedTargets = try values.decodeIfPresent(
                [String: NutritionDailyTarget].self,
                forKey: .lockedTargets
            ) ?? [:]
        }
    }

    private let file: URL?
    private var memory = History()

    public init(file: URL?) {
        self.file = file
    }

    public func fetchAll() throws -> [DailyHealthSnapshot] {
        let history = try readHistory()
        return sorted(history.current)
    }

    public func replace(with snapshots: [DailyHealthSnapshot]) throws -> [DailyHealthSnapshot] {
        let history = try readHistory()
        var updated = history.current
        for snapshot in snapshots where snapshot.nutrition?.source == .fitatuImport {
            updated[snapshot.id] = preservingPriorTarget(for: snapshot, prior: updated[snapshot.id])
        }
        if updated != history.current {
            try writeHistory(History(
                current: updated,
                previous: history.current,
                agreement: history.agreement,
                dailyGoals: history.dailyGoals,
                reviewedDayIDs: history.reviewedDayIDs,
                lockedTargets: history.lockedTargets
            ))
        }
        return sorted(updated)
    }

    /// Removes all retained Fitatu imports. Separate from disconnecting Fitatu; never removes other sources.
    public func removeAll() throws -> [DailyHealthSnapshot] {
        let history = try readHistory()
        if history.current.isEmpty {
            return []
        }
        try writeHistory(History(
            current: [:],
            previous: history.current,
            agreement: history.agreement,
            dailyGoals: history.dailyGoals,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ))
        return []
    }

    public func undo() throws -> [DailyHealthSnapshot] {
        let history = try readHistory()
        guard let previous = history.previous else {
            return sorted(history.current)
        }
        try writeHistory(History(
            current: previous,
            agreement: history.agreement,
            dailyGoals: history.dailyGoals,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ))
        return sorted(previous)
    }

    public func loadTargetAgreement() throws -> NutritionTargetAgreement? {
        try readHistory().agreement
    }

    public func saveTargetAgreement(_ agreement: NutritionTargetAgreement?) throws {
        let history = try readHistory()
        try writeHistory(History(
            current: history.current,
            previous: history.previous,
            agreement: agreement,
            dailyGoals: history.dailyGoals,
            reviewedDayIDs: history.reviewedDayIDs,
            lockedTargets: history.lockedTargets
        ))
    }

    public func loadDailyGoals() throws -> NutritionDailyTarget? {
        try readHistory().dailyGoals
    }

    public func saveDailyGoals(_ goals: NutritionDailyTarget?) throws {
        var history = try readHistory()
        history.dailyGoals = goals
        try writeHistory(history)
    }

    public func reviewedDayIDs() throws -> Set<String> {
        try readHistory().reviewedDayIDs
    }

    public func reviewDay(id: String, target: NutritionDailyTarget? = nil) throws -> Set<String> {
        let history = try readHistory()
        var reviewed = history.reviewedDayIDs
        reviewed.insert(id)
        var lockedTargets = history.lockedTargets
        if let target {
            lockedTargets[id] = target
        }
        try writeHistory(History(
            current: history.current,
            previous: history.previous,
            agreement: history.agreement,
            dailyGoals: history.dailyGoals,
            reviewedDayIDs: reviewed,
            lockedTargets: lockedTargets
        ))
        return reviewed
    }

    public func lockedTargets() throws -> [String: NutritionDailyTarget] {
        try readHistory().lockedTargets
    }

    private func readHistory() throws -> History {
        guard let file else { return memory }
        return try JSONFileStorage.read(History.self, from: file, default: History())
    }

    private func writeHistory(_ history: History) throws {
        guard let file else {
            memory = history
            return
        }
        try JSONFileStorage.write(history, to: file)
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
            reportedFields: nutrition.reportedFields,
            isPartialDay: nutrition.isPartialDay,
            hasImportedTargets: priorNutrition.hasImportedTargets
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
