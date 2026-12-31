import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

/// Live on-device tool executor connecting the BYOK AI harness to every Bio-Coach store and repository.
extension BioCoachAppToolExecutor {
    func computeProactiveSignals(now: Date = Date()) async -> [ProactiveCoachSignal] {
        let plans = await loadPlansSafe()
        let busy = await loadCalendarBusyWindowsSafe(from: now, days: 7)
        return ProactiveCoachEngine.signals(
            sessions: trainingStore.state.history,
            snapshots: health.snapshots,
            plans: plans,
            busyWindows: busy,
            now: now
        )
    }

    func loadPlansSafe() async -> [PlannedActivityBlock] {
        do { return try await planRepository.fetchAll() } catch { return [] }
    }

    func loadMemoriesSafe() async -> [CoachMemoryNote] {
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
