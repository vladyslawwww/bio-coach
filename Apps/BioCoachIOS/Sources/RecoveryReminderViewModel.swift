import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation

struct RecoveryReminderPreferences: Sendable {
    let enabled: Bool
    let quietHours: RecoveryQuietHours
    let discreetPreview: Bool
}

@MainActor
@Observable
final class RecoveryReminderViewModel {
    private(set) var actions: [RecoveryReminderAction] = []
    private let stateStore = UserDefaultsRecoveryReminderStateStore()
    private let coordinator = RecoveryReminderRuntime.coordinator

    func refresh(
        health: HealthStore,
        plans: [PlannedActivityBlock],
        planChanges: [ActivityPlanChange],
        workouts: [WorkoutSession],
        preferences: RecoveryReminderPreferences
    ) async throws {
        let now = health.now()
        let dayID = health.currentDayId
        let skipped = await stateStore.loadSkippedActionIDs(dayID: dayID)
        let evidence = RecoveryReminderEvidenceState(
            dailyCheckInComplete: health.manualByDayId[dayID] != nil,
            nutrition: health.todaySnapshot?.nutrition,
            nutritionReviewed: health.reviewedNutritionDayIDs.contains(dayID),
            skippedActionIDs: skipped
        )
        let planning = RecoveryReminderPlanningState(
            plans: plans,
            planChanges: planChanges,
            workouts: workouts
        )
        actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: now,
            calendar: health.calendar,
            evidence: evidence,
            planning: planning
        ))
        let pauseSnapshot = try await WellnessRoutineRepository.local.snapshot()
        let routinePauseIsActive = pauseSnapshot.routinePause?.isActive(at: now) == true
        if routinePauseIsActive {
            actions = []
        }
        guard preferences.enabled else {
            try await coordinator.cancelAll(dayID: dayID)
            return
        }
        let timing = RecoveryReminderTiming(
            now: now,
            quietHours: preferences.quietHours,
            snoozedUntil: RecoveryReminderNotificationController.shared.snoozedUntil(dayID: dayID),
            calendar: health.calendar
        )
        try await coordinator.reconcile(RecoveryReminderReconciliation(
            dayID: dayID,
            actions: actions,
            timing: timing,
            discreetPreview: preferences.discreetPreview,
            routinePauseIsActive: routinePauseIsActive
        ))
    }

    func skip(actionID: String, dayID: String) async throws {
        var skipped = await stateStore.loadSkippedActionIDs(dayID: dayID)
        skipped.insert(actionID)
        await stateStore.saveSkippedActionIDs(skipped, dayID: dayID)
    }

    func acknowledge(dayID: String) async throws {
        try await coordinator.acknowledge(dayID: dayID)
    }

    func snoozed(dayID: String) async throws {
        try await coordinator.markFollowUpHandled(dayID: dayID)
    }
}
