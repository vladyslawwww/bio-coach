import Foundation
import OSLog
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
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
    private let routine = DailyRoutineRepository.local
    private let wellness = WellnessRoutineRepository.local
    private let calendar = Calendar.current

    init(health: HealthStore) {
        self.health = health
    }

    func connect() {
        SurfaceHandler.perform = { [weak self] in try await self?.perform($0) }
        SurfaceHandler.changeRest = { await RestTimerCenter.shared.change($0) }
        SurfaceHandler.hideRoutine = { await RoutineLockScreen.hide(at: .now, calendar: .current) }
        SurfaceHandler.open = { SpindleAppDelegate.open($0) }
        WatchLink.shared.connect(
            perform: { [weak self] in try await self?.perform($0, at: $1) },
            onWorkout: { [weak self] in await self?.followChange() }
        )
    }

    /// - Parameter date: When it was tapped. A tap on the Watch can arrive hours later.
    func perform(_ action: SurfaceAction, at date: Date = .now) async throws {
        switch action {
        case .logBottle:
            _ = try await wellness.update { try $0.logBottle(at: date) }
        case let .finishStep(id, dayID):
            guard dayID == DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar) else { break }
            try await finish(id, dayID: dayID, at: date)
        }
        await followChange()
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
    private func finish(_ id: String, dayID: String, at now: Date) async throws {
        let archive = try await routine.loadArchive()
        guard let item = archive.config.items.first(where: { $0.id == id && $0.isEnabled }) else { return }
        let slots = item.kind.supplementSlots
        let supplements = try await wellness.snapshot().supplements
        if item.kind == .hydrationTarget {
            _ = try await wellness.update { try $0.logBottle(at: now) }
        } else if supplements.contains(where: { slots.contains($0.timingSlot) }) {
            let calendar = calendar
            _ = try await wellness.update {
                try $0.logDueSupplements(in: slots, on: now, calendar: calendar)
            }
        } else {
            _ = try await routine.replaceItemStatus(
                itemID: id, dayID: dayID, to: .completed, ifCurrent: .open
            )
        }
    }

    private func refresh(at now: Date) async throws {
        await health.loadAgain()
        let archive = try await routine.loadArchive()
        let input = try await HistoricalAnalytics3DEngine.Input(
            workouts: TrainingSessionStore.localRepository.fetchAll(),
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot(),
            measurements: MeasurementCheckInRepository.local.snapshot(),
            referenceDate: now,
            calendar: calendar
        )
        await Self.publish(archive: archive, input: input)
        await RoutineReminderScheduler.sync(
            RoutineReminderPlan(archive: archive, input: input), now: now, calendar: calendar
        )
    }

    /// Hands the coming days to widgets and the Lock Screen.
    static func publish(archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input) async {
        // Nothing can be read while the iPhone is locked, so what is shown already is more accurate.
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        let days = TodayGlance.upcoming(archive: archive, input: input)
        do {
            if try TodayGlanceFile.shared.save(days) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            logger.error("Could not save the day for widgets.")
        }
        await WatchLink.shared.update(days: days, workouts: input.workouts)
        if let today = days.first {
            await RoutineLockScreen.update(from: today)
        }
    }
}
