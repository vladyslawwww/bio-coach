import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AppRootView {
    var toDoActions: SpindleToDoActions {
        SpindleToDoActions(
            start: start,
            markDone: markDone,
            skip: { item in
                update("Skipped \(item.item.title) for today.") {
                    await dailyRoutine.markSkipped(itemID: item.item.id, dayID: routineEvaluation.dayID)
                }
            },
            restore: { item in
                update("\(item.item.title) is back on the list.") {
                    await dailyRoutine.clearOverride(itemID: item.item.id, dayID: routineEvaluation.dayID)
                }
            },
            undo: dailyRoutine.canUndo ? undoLastChange : nil,
            showOnLockScreen: showOnLockScreen
        )
    }

    private func showOnLockScreen(_ slot: RoutineSlot) {
        let glance = TodayGlance(archive: dailyRoutine.archive, input: analyticsInput)
        let finished = routineEvaluation.items(for: slot).count(where: \.status.isDoneOrSkipped)
        Task { await RoutineLockScreen.show(slot, finished: finished, glance: glance) }
    }

    private func undoLastChange() {
        update("Undone.") { await dailyRoutine.undoLastChange() }
    }

    private func start(_ item: EvaluatedRoutineItem) {
        switch item.item.kind {
        case .weighIn, .bodyMeasurements: sheet = .body
        case .moodEnergyCheckIn: sheet = .checkIn
        case .morningSupplements: takeSupplements([.morning, .withMeal])
        case .eveningSupplements: takeSupplements([.evening])
        case .caffeineLog: sheet = .caffeine
        case .hydrationTarget:
            Task {
                _ = await wellness.logOneBottle()
                notice = wellness.status
            }
        case .workoutOrMVS: openTraining()
        case .eveningCloseout: markDone(item)
        }
    }

    private func markDone(_ item: EvaluatedRoutineItem) {
        update("\(item.item.title) done.") {
            await dailyRoutine.markCompleted(itemID: item.item.id, dayID: routineEvaluation.dayID)
        }
    }

    private func takeSupplements(_ slots: Set<SupplementTimingSlot>) {
        guard wellness.snapshot.supplements.contains(where: { slots.contains($0.timingSlot) }) else {
            sheet = .supplements
            return
        }
        Task {
            _ = await wellness.logDueSupplements(in: slots, at: health.now(), calendar: health.calendar)
            notice = wellness.status
        }
    }

    private func update(_ message: String, _ change: @escaping @MainActor () async -> Bool) {
        Task {
            if await change() {
                notice = message
            }
        }
    }
}
