import SpindleDomain

/// Reads and writes what a suggestion may change, which two stores keep.
@MainActor
struct AdjustableSettingsStore {
    struct Conflict: Error {}

    let routine: DailyRoutineStore
    let health: HealthStore

    var hasLoaded: Bool {
        routine.hasLoaded && health.hasLoadedFoodGoals
    }

    var current: AdjustableSettings {
        AdjustableSettings(routine: routine.archive.config, food: health.nutritionDailyGoals)
    }

    /// Writes both or neither.
    func write(_ next: AdjustableSettings, over current: AdjustableSettings) async throws {
        if next.food != current.food {
            guard await health.saveDailyNutritionGoals(next.food) else { throw Conflict() }
        }
        if next.routine != current.routine {
            guard await routine.replaceConfig(next.routine, ifCurrent: current.routine) else {
                if next.food != current.food {
                    _ = await health.saveDailyNutritionGoals(current.food)
                }
                throw Conflict()
            }
        }
    }
}
