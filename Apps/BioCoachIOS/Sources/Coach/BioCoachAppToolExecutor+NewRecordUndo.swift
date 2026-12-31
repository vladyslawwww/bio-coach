extension BioCoachAppToolExecutor {
    func undoNewRecord(kind: String, value: String) async -> Bool? {
        switch kind {
        case "restore_routine_reminders": await undoRoutineReminders(value)
        case "restore_training_window": undoTrainingWindow(value)
        case "restore_workout_metadata": await undoWorkoutMetadata(value)
        case "restore_habit_reminder": await undoHabitReminder(value)
        case "restore_coach_health_record": await undoCoachHealthRecord(value)
        case "restore_gym_profiles": await undoGymEdit(value)
        default: nil
        }
    }
}
