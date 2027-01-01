import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Offers changes that fit the goals and real use, and takes them back. Nothing changes without a yes.
@MainActor
@Observable
final class SuggestionStore {
    private let repository: SuggestionRepository
    private let settings: AdjustableSettingsStore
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
    private var saveFailed = false
    private var loadFailed = false
    private var triedAt: Date?

    init(
        repository: SuggestionRepository, routine: DailyRoutineStore, goals: GoalStore, health: HealthStore
    ) {
        self.repository = repository
        self.routine = routine
        settings = AdjustableSettingsStore(routine: routine, health: health)
        self.goals = goals
        self.health = health
    }

    /// What went wrong, if anything did.
    var status: String? {
        if loadFailed || !settings.hasLoaded {
            return "Could not load your suggestions."
        }
        return saveFailed ? "Could not save that. Nothing changed." : nil
    }

    func forgetError() {
        saveFailed = false
    }

    var inUse: [Suggestion] {
        memory.inUse
    }

    /// Call it whenever the logs, the goals or the day's list changed.
    func refresh(_ input: HistoricalAnalytics3DEngine.Input) async {
        // Settings that are not read yet would look like a change.
        guard settings.hasLoaded else { return }
        lastInput = input
        // Its own change must not look like one made by hand.
        guard !isSaving else { return }
        revision += 1
        let mine = revision
        do {
            var next = try await repository.load()
            guard mine == revision, !isSaving else { return }
            let loaded = next
            next.look(at: settings.current, now: health.now())
            if next != loaded {
                try await repository.save(next)
            }
            guard mine == revision, !isSaving else { return }
            memory = next
            loadFailed = false
        } catch {
            loadFailed = true
            return
        }
        if let triedAt, !health.calendar.isDate(triedAt, inSameDayAs: health.now()) {
            justTried = nil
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
            to: { current in
                // Offered for another value than the one that holds now.
                guard current.holds(suggestion.from) else { throw AdjustableSettingsStore.Conflict() }
                return try suggestion.to.applied(to: current)
            },
            remember: { $0.tried(suggestion, leaving: $1, now: $2) },
            done: "Done. You can undo it under Suggestions."
        )
        justTried = started ? inUse.last : nil
        triedAt = health.now()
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
        saveFailed = false
        justTried = nil
        let changed = await save(to: next, remember: remember)
        isSaving = false
        if changed {
            AccessibilityNotification.Announcement(done).post()
        } else {
            saveFailed = true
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
        let before = settings.current
        do {
            // Whatever was changed by hand a moment ago counts as seen before this is added to it.
            var changed = memory
            changed.look(at: before, now: health.now())
            let after = try next(before)
            try await settings.write(after, over: before)
            remember(&changed, after, health.now())
            do {
                try await repository.save(changed)
            } catch {
                try await settings.write(before, over: after)
                throw error
            }
            memory = changed
            // What was just answered goes at once, and does not wait for the next look at the logs.
            open = memory.open(open, now: health.now()).filter { after.holds($0.from) }
            offer = memory.offer(from: open, now: health.now(), calendar: health.calendar)
            return true
        } catch {
            return false
        }
    }
}
