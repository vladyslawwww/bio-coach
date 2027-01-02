import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain
import SpindlePersistence
import SpindleSync

/// Live on-device tool executor connecting the BYOK AI harness to every Spindle store and repository.
extension SpindleAppToolExecutor {
    /// A pattern the user opened from a notification comes first.
    func computeProactiveSignals(opened: String?, now: Date = Date()) async -> [ProactiveClewSignal] {
        let plans = await loadPlansSafe()
        let busy = await loadCalendarBusyWindowsSafe(from: now, days: 7)
        let patterns = await healthPatterns().filter { !HiddenPatterns.ids.contains($0.id) }
        let signals = ProactiveClewEngine.signals(
            sessions: trainingStore.state.history,
            snapshots: health.snapshots,
            plans: plans,
            busyWindows: busy,
            patterns: patterns.filter { $0.id == opened } + patterns,
            now: now
        )
        guard let opened else { return signals }
        return signals.filter { $0.patternID == opened } + signals.filter { $0.patternID != opened }
    }

    func loadPlansSafe() async -> [PlannedActivityBlock] {
        await currentPlans() ?? []
    }

    /// Plans after following what the user moved or deleted in their calendar, or nil when unreadable.
    func currentPlans() async -> [PlannedActivityBlock]? {
        do {
            try await serializedPlanWrite { try await linkedPlans.followCalendarChanges(now: health.now()) }
        } catch {
            // The calendar could not be read. Saved plans stay as they are until the next try.
        }
        do { return try await planRepository.fetchAll() } catch { return nil }
    }

    func loadMemoriesSafe() async -> [ClewMemoryNote] {
        do { return try await memoryRepository.loadMemories() } catch { return [] }
    }

    func loadTrainingStyleSafe() async -> TrainingStylePreferences {
        do { return try await styleRepository.load() ?? .standard } catch { return .standard }
    }

    func loadCalendarBusyWindowsSafe(from start: Date, days: Int) async -> [CalendarBusyWindow] {
        guard await calendarSource.permissionStatus() == .authorized else { return [] }
        do {
            let calendars = try await calendarSource.fetchCalendars()
            let ids = Set(calendars.map(\.id))
            guard !ids.isEmpty, let end = health.calendar.date(
                byAdding: .day,
                value: max(1, min(days, 14)),
                to: start
            ) else { return [] }
            return try await calendarSource.fetchBusyWindows(calendarIds: ids, startDate: start, endDate: end)
        } catch {
            return []
        }
    }
}
