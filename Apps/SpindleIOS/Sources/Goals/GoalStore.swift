import SpindleDomain
import SpindlePersistence
import SwiftUI

@MainActor
@Observable
final class GoalStore {
    private struct Conflict: Error {}

    private let repository: BodyGoalRepository
    private let routine: DailyRoutineStore
    private let health: HealthStore
    private(set) var result: BodyGoal?
    private(set) var status: String?
    /// What the last save replaced, until something else changes.
    private(set) var previous: GoalSettings?

    init(repository: BodyGoalRepository, routine: DailyRoutineStore, health: HealthStore) {
        self.repository = repository
        self.routine = routine
        self.health = health
    }

    var settings: GoalSettings {
        GoalSettings(
            result: result,
            pillars: routine.archive.config.pillarThresholds,
            food: health.nutritionDailyGoals
        )
    }

    func refresh() async {
        do {
            result = try await repository.load()
            status = nil
        } catch {
            status = "Could not load your goals."
        }
    }

    /// Saves all of it or none of it, and only when nothing else changed the goals since `expected`.
    func save(_ next: GoalSettings, ifCurrent expected: GoalSettings) async -> Bool {
        await refresh()
        await routine.refresh()
        guard settings == expected else {
            status = "Your goals changed somewhere else. Look again, then save."
            return false
        }
        do {
            try await write(next, over: expected)
            previous = expected
            status = "Goals saved."
            return true
        } catch {
            do {
                try await write(expected, over: settings)
                status = "Could not save. Your goals are as they were."
            } catch {
                status = "Only some of your goals were saved. Check them below."
            }
            return false
        }
    }

    func undo() async -> Bool {
        guard let previous, await save(previous, ifCurrent: settings) else { return false }
        self.previous = nil
        status = "Your earlier goals are back."
        return true
    }

    private func write(_ next: GoalSettings, over current: GoalSettings) async throws {
        if next.result != current.result {
            guard try await repository.replace(next.result, ifCurrent: current.result)
            else { throw Conflict() }
            result = next.result
        }
        if next.pillars != current.pillars {
            let config = routine.archive.config
            let updated = try config.replacing(pillarThresholds: next.pillars)
            guard await routine.replaceConfig(updated, ifCurrent: config) else { throw Conflict() }
        }
        if next.food != current.food {
            guard await health.saveDailyNutritionGoals(next.food) else { throw Conflict() }
        }
    }
}
