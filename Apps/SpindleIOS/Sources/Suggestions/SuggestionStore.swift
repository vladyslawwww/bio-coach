import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Offers changes that fit the goals and real use, and takes them back. Nothing changes without a yes.
@MainActor
@Observable
final class SuggestionStore {
    private struct Conflict: Error {}

    private let repository: SuggestionRepository
    private let routine: DailyRoutineStore
    private let goals: GoalStore
    private let health: HealthStore
    private var memory = SuggestionMemory()
    private var isSaving = false
    private var revision = 0
    private var lastInput: HistoricalAnalytics3DEngine.Input?
    /// What could be tried now, most useful first.
    private(set) var open: [Suggestion] = []
    /// The one the day brings up, if any.
    private(set) var offer: Suggestion?
    /// The last one tried from the day, so it can be taken back right where it was.
    private(set) var justTried: Suggestion?
    /// What went wrong, if anything did.
    private(set) var status: String?

    init(
        repository: SuggestionRepository, routine: DailyRoutineStore, goals: GoalStore, health: HealthStore
    ) {
        self.repository = repository
        self.routine = routine
        self.goals = goals
        self.health = health
    }

    var inUse: [Suggestion] {
        memory.inUse
    }

    private var settings: AdjustableSettings {
        AdjustableSettings(routine: routine.archive.config, food: goals.settings.food)
    }

    /// Call it whenever the logs, the goals or the day's list changed.
    func refresh(_ input: HistoricalAnalytics3DEngine.Input) async {
        lastInput = input
        // Its own change must not look like one made by hand.
        guard !isSaving else { return }
        revision += 1
        let mine = revision
        do {
            var next = try await repository.load()
            guard mine == revision, !isSaving else { return }
            let loaded = next
            next.look(at: settings, now: health.now())
            if next != loaded {
                try await repository.save(next)
            }
            guard mine == revision, !isSaving else { return }
            memory = next
        } catch {
            status = "Could not load your suggestions."
            return
        }
        let archive = routine.archive
        let goals = goals.settings
        // Years of logs take a moment to go through, and the day should not stutter for it.
        let found = await Task.detached {
            SuggestionEngine.suggestions(archive: archive, goals: goals, input: input)
        }.value
        guard mine == revision, !isSaving else { return }
        open = memory.open(found, now: health.now())
        offer = memory.offer(from: open, now: health.now(), calendar: health.calendar)
    }

    @discardableResult
    func start(_ suggestion: Suggestion) async -> Bool {
        let started = await change(
            to: { try suggestion.to.applied(to: $0) },
            remember: { $0.tried(suggestion, leaving: $1, now: $2) },
            done: "Done. You can undo it under Suggestions."
        )
        justTried = started ? inUse.last : nil
        return started
    }

    @discardableResult
    func refuse(_ suggestion: Suggestion) async -> Bool {
        await change(
            to: { $0 },
            remember: { memory, _, now in
                memory.refused(suggestion, now: now)
            },
            done: "It will not come up again for three months."
        )
    }

    @discardableResult
    func undo(_ suggestions: [Suggestion]) async -> Bool {
        await change(
            to: { try SuggestionMemory.undoing(suggestions, in: $0) },
            remember: { $0.undid(suggestions, leaving: $1, now: $2) },
            done: suggestions.count == 1 ? "It is back as it was." : "Everything is back as it was."
        )
    }

    private func change(
        to next: (AdjustableSettings) throws -> AdjustableSettings,
        remember: (inout SuggestionMemory, AdjustableSettings, Date) -> Void,
        done: String
    ) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        status = nil
        justTried = nil
        let changed = await save(to: next, remember: remember)
        isSaving = false
        if changed {
            AccessibilityNotification.Announcement(done).post()
        } else {
            status = "Could not save that. Nothing changed."
        }
        if let lastInput {
            await refresh(lastInput)
        }
        return changed
    }

    private func save(
        to next: (AdjustableSettings) throws -> AdjustableSettings,
        remember: (inout SuggestionMemory, AdjustableSettings, Date) -> Void
    ) async -> Bool {
        let before = settings
        do {
            let after = try next(before)
            try await write(after, over: before)
            var changed = memory
            remember(&changed, after, health.now())
            do {
                try await repository.save(changed)
            } catch {
                try await write(before, over: after)
                throw error
            }
            memory = changed
            return true
        } catch {
            return false
        }
    }

    private func write(_ next: AdjustableSettings, over current: AdjustableSettings) async throws {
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
