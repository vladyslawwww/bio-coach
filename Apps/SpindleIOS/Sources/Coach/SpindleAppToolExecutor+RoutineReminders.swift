import Foundation
import SpindleCoach

extension SpindleAppToolExecutor {
    func writeRoutineReminders(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let oldValue = UserDefaults.standard.bool(forKey: RoutineNotificationScheduler.enabledKey)
        guard
            let enabled = call.arguments["enabled"]?.boolValue,
            await applyRoutineReminders(enabled)
        else {
            return errorOutcome(tool: call.name, message: "Manage notification access in iOS Settings.")
        }
        return settingChange(call, title: "Updated routine reminders", undo: encodeUndoPayload(
            prefix: "restore_routine_reminders", value: oldValue
        ))
    }

    func undoRoutineReminders(_ value: String) async -> Bool {
        guard let enabled: Bool = decodeUndoPayload(base64: value) else { return false }
        return await applyRoutineReminders(enabled)
    }

    private func applyRoutineReminders(_ enabled: Bool) async -> Bool {
        guard await RoutineNotificationScheduler.setEnabled(enabled, requestPermission: false)
        else { return false }
        let isPaused = wellness.snapshot.pause(on: health.now(), calendar: health.calendar) != nil
        if enabled, !isPaused {
            await dailyRoutine.refresh()
            await measurements.refresh()
            await RoutineNotificationScheduler.sync(
                config: dailyRoutine.archive.config,
                measurements: measurements.snapshot,
                finishedSlots: evaluatedRoutine().finishedSlots,
                now: health.now(),
                calendar: health.calendar
            )
        }
        return true
    }
}
