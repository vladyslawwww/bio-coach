import Foundation
import OSLog
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SpindleSync
import UIKit
import WidgetKit

extension Notification.Name {
    /// Posted after a widget, notification or Live Activity changed saved data.
    static let spindleChangedOutsideApp = Notification.Name("spindle.changedOutsideApp")
}

/// Carries out taps made outside the app and redraws every surface, also while no window is open.
@MainActor
final class SpindleSurfaces {
    private static let logger = Logger(subsystem: "io.github.vladyslawwww.spindle", category: "surfaces")
    private let health: HealthStore
    private let routine: DailyRoutineRepository
    private let wellness = WellnessRoutineRepository.local
    private let calendar = Calendar.current

    init(health: HealthStore, routine: DailyRoutineRepository = .local) {
        self.health = health
        self.routine = routine
    }

    func connect() {
        SurfaceHandler.perform = { [weak self] in try await self?.perform($0) }
        SurfaceHandler.changeRest = { await RestTimerCenter.shared.change($0) }
        SurfaceHandler.hideRoutine = { await RoutineLockScreen.hide(at: .now, calendar: .current) }
        SurfaceHandler.open = { SpindleAppDelegate.open($0) }
        WatchLink.shared.connect(
            save: { [weak self] in try await self?.save($0) },
            onChange: { [weak self] in await self?.followChange() }
        )
    }

    func perform(_ action: SurfaceAction) async throws {
        try await save(WatchAction(action: action, date: .now))
        await followChange()
    }

    /// Saves a tap at the time it was made, which on the Watch can be hours ago. Saving it again adds
    /// nothing.
    private func save(_ tap: WatchAction) async throws {
        switch tap.action {
        case .logBottle:
            _ = try await wellness.update { try $0.logBottle(id: tap.id, at: tap.date) }
        case let .finishStep(id, dayID):
            guard dayID == DailyHealthSnapshot.dayIdentifier(for: tap.date, calendar: calendar)
            else { return }
            try await finish(id, dayID: dayID, tap: tap)
        }
    }

    /// Updates the open app and every other surface after something was saved outside it.
    private func followChange() async {
        NotificationCenter.default.post(name: .spindleChangedOutsideApp, object: nil)
        do {
            try await refresh(at: .now)
        } catch {
            // The change is saved. Reporting a failure here would make people tap twice.
            Self.logger.error("Could not redraw after a saved change.")
        }
    }

    /// Does what the step stands for. Taking a stack logs its supplements instead of only ticking a box.
    private func finish(_ id: String, dayID: String, tap: WatchAction) async throws {
        let archive = try await routine.loadArchive()
        guard let item = archive.config.items.first(where: { $0.id == id && $0.isEnabled }) else { return }
        let slots = item.kind.supplementSlots
        let supplements = try await wellness.snapshot().supplements
        if item.kind == .hydrationTarget {
            _ = try await wellness.update { try $0.logBottle(id: tap.id, at: tap.date) }
        } else if supplements.contains(where: { slots.contains($0.timingSlot) }) {
            let calendar = calendar
            _ = try await wellness.update {
                try $0.logDueSupplements(in: slots, on: tap.date, calendar: calendar)
            }
        } else {
            _ = try await routine.replaceItemStatus(
                itemID: id, dayID: dayID, to: .completed, ifCurrent: .open
            )
        }
    }

    private func refresh(at now: Date) async throws {
        let savedTaps = await WatchLink.shared.savedTaps()
        await health.loadAgain()
        let archive = try await routine.loadArchive()
        let input = try await HistoricalAnalytics3DEngine.Input(
            workouts: TrainingSessionStore.localRepository.fetchAll(),
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot(),
            measurements: MeasurementCheckInRepository.local.snapshot(),
            cardio: ConditioningSessionRepository.local.sessions(),
            referenceDate: now,
            calendar: calendar
        )
        await Self.publish(archive: archive, input: input, savedTaps: savedTaps)
        await RoutineReminderScheduler.sync(
            RoutineReminderPlan(archive: archive, input: input), now: now, calendar: calendar
        )
    }

    /// Hands the coming days to widgets, the Lock Screen and the Watch.
    /// - Parameter savedTaps: The Watch taps saved before `input` was read, or nil when unknown.
    static func publish(
        archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input, savedTaps: [UUID]?
    ) async {
        // Nothing can be read while the iPhone is locked, so what is shown already is more accurate.
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        let settings = UserDefaults.standard
        let look = settings.string(forKey: SkyLook.storageKey).flatMap(SkyLook.init) ?? .day
        let days = TodayGlance.upcoming(
            archive: archive,
            input: input,
            look: look,
            isCalm: settings.bool(forKey: SensorySafePreference.storageKey)
        )
        do {
            if try TodayGlanceFile.shared.save(days) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            logger.error("Could not save the day for widgets.")
        }
        if let savedTaps {
            await WatchLink.shared.update(
                days: days,
                workouts: input.workouts,
                waterLogs: input.wellnessSnapshot.waterLogs,
                savedTaps: savedTaps
            )
        }
        if let today = days.first {
            await RoutineLockScreen.update(from: today)
        }
    }
}
