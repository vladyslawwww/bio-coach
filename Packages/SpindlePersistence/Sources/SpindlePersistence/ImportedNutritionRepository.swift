public import Foundation
public import SpindleDomain

/// Stores CSV totals separately from manual check-ins and Apple Health data.
public actor ImportedNutritionRepository {
    private struct History: Codable {
        var current: [String: DailyHealthSnapshot] = [:]
        var previous: [String: DailyHealthSnapshot]?
        var agreement: NutritionTargetAgreement?
        var dailyGoals: NutritionDailyTarget?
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
        var history = try readHistory()
        var updated = history.current
        for snapshot in snapshots where snapshot.nutrition?.source == .fitatuImport {
            updated[snapshot.id] = preservingPriorTarget(for: snapshot, prior: updated[snapshot.id])
        }
        if updated != history.current {
            history.previous = history.current
            history.current = updated
            try writeHistory(history)
        }
        return sorted(updated)
    }

    public func undo() throws -> [DailyHealthSnapshot] {
        var history = try readHistory()
        guard let previous = history.previous else {
            return sorted(history.current)
        }
        history.current = previous
        history.previous = nil
        try writeHistory(history)
        return sorted(previous)
    }

    public func loadTargetAgreement() throws -> NutritionTargetAgreement? {
        try readHistory().agreement
    }

    public func saveTargetAgreement(_ agreement: NutritionTargetAgreement?) throws {
        var history = try readHistory()
        history.agreement = agreement
        try writeHistory(history)
    }

    public func loadDailyGoals() throws -> NutritionDailyTarget? {
        try readHistory().dailyGoals
    }

    public func saveDailyGoals(_ goals: NutritionDailyTarget?) throws {
        var history = try readHistory()
        history.dailyGoals = goals
        try writeHistory(history)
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
