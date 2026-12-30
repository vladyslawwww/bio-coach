import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension TodayView {
    func handlePrimaryAction(_ evaluated: EvaluatedRoutineItem) {
        switch evaluated.item.kind {
        case .weighIn, .bodyMeasurements:
            showBodySheet = true
        case .moodEnergyCheckIn:
            showMoodSheet = true
        case .morningSupplements:
            triggerSupplementsAction(for: [.morning, .withMeal])
        case .eveningSupplements:
            triggerSupplementsAction(for: [.evening])
        case .caffeineLog:
            showCaffeineSheet = true
        case .hydrationTarget:
            Task {
                _ = await wellness.logOneBottle()
                feedbackNotice = wellness.status
            }
        case .workoutOrMVS:
            onOpenTrain()
        case .eveningCloseout:
            handleMarkDone(evaluated)
        }
    }

    private func triggerSupplementsAction(for slots: Set<SupplementTimingSlot>) {
        let scheduled = wellness.snapshot.allSupplements.filter { slots.contains($0.timingSlot) }
        if scheduled.isEmpty {
            showSupplementsSheet = true
            return
        }
        Task {
            _ = await wellness.logDueSupplements(for: slots, at: health.now(), calendar: health.calendar)
            feedbackNotice = wellness.status
        }
    }

    func handleMarkDone(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.markCompleted(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "\(evaluated.item.title) done"
            }
        }
    }

    func handleSkip(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.markSkipped(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "Skipped \(evaluated.item.title) today — zero shame"
            }
        }
    }

    func handleResetItem(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.clearOverride(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "Restored \(evaluated.item.title)"
            }
        }
    }

    func handleUndo() {
        Task {
            if await dailyRoutine.undoLastChange() {
                feedbackNotice = dailyRoutine.status
            }
        }
    }
}
