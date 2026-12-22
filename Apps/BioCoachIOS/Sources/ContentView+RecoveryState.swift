import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension ContentView {
    var widgetSnapshot: TodayWidgetSnapshot? {
        guard loadsDeviceWorkouts, hasLoadedWidgetInputs else { return nil }
        let date = health.now()
        let calendar = health.calendar
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        let recordedWorkouts = workouts + health.snapshots.flatMap(\.workouts)
        return TodayWidgetSnapshot(
            date: date,
            calendar: calendar,
            hasCheckIn: health.manualByDayId[dayID] != nil,
            hasWorkout: recordedWorkouts.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
        )
    }

    func refreshWorkouts() async {
        guard loadsDeviceWorkouts else { return }
        workoutRefreshGeneration += 1
        let generation = workoutRefreshGeneration
        do {
            let savedWorkouts = try await TrainingSessionStore.localRepository.fetchAll()
            guard generation == workoutRefreshGeneration else { return }
            workouts = savedWorkouts
        } catch {
            guard generation == workoutRefreshGeneration else { return }
            health.bannerMessage = "Could not load saved workouts."
        }
    }

    var canUndoPlanChange: Bool {
        guard let change = planChanges.last, change.canUndo else { return false }
        return savedPlans.first(where: { $0.id == change.planID }) == change.after
    }

    func undoPlanChange(_ change: ActivityPlanChange) {
        let releaseProofNow = scenario.releaseProofReferenceDate
        Task {
            let planner = CalendarPlanner(
                persists: scenario != .missedSessionRecovery && !scenario.isReleaseProof,
                startsOffline: scenario == .missedSessionRecovery,
                repository: planRepository,
                routineRepository: scenario.isReleaseProof ? WellnessRoutineRepository(file: nil) : nil,
                preferenceRepository: scenario.isReleaseProof ? CoachPreferenceRepository(file: nil) : .local,
                source: calendarSource,
                now: { releaseProofNow ?? Date() }
            )
            await planner.undoRecovery(change)
            if planner.message != "Undid the latest plan change." {
                health.bannerMessage = planner.message
            }
            await refreshPlanChanges()
        }
    }

    func refreshRecoveryReminders() async {
        guard loadsDeviceWorkouts else { return }
        let preferences = RecoveryReminderPreferences(
            enabled: recoveryRemindersEnabled,
            quietHours: RecoveryQuietHours(startHour: quietStartHour, endHour: quietEndHour),
            discreetPreview: discreetRecoveryPreviews
        )
        do {
            try await reminderModel.refresh(
                health: health,
                planning: RecoveryReminderPlanningState(
                    plans: savedPlans,
                    planChanges: planChanges,
                    workouts: workouts + snapshots.flatMap(\.workouts),
                    activityMatches: activityMatches
                ),
                preferences: preferences
            )
        } catch {
            health.bannerMessage = "Could not update recovery reminders."
        }
    }
}
