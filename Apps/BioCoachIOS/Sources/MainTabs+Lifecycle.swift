import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension MainTabsView {
    private func routineReminderRefresh(_ evaluation: DailyRoutineEvaluation) -> RoutineReminderRefresh {
        RoutineReminderRefresh(
            enabled: routineReminders,
            isReady: scenePhase == .active && routineIsCurrent,
            config: dailyRoutine.archive.config,
            measurements: measurements.snapshot,
            dayID: evaluation.dayID,
            finishedSlots: evaluation.finishedSlots
        )
    }

    private struct RoutineReminderRefresh: Equatable {
        let enabled: Bool
        let isReady: Bool
        let config: DailyRoutineConfig
        let measurements: MeasurementCheckInSnapshot
        let dayID: String
        let finishedSlots: Set<RoutineSlot>
    }

    func withTabLifecycle(_ tabs: some View) -> some View {
        let shouldSync = scenePhase == .active && health.canRefreshAppleHealth
        return withRoutineSync(tabs)
            .task { await loadTrainingAndHealth() }
            .task { await coachStore.loadSavedState() }
            .onChange(of: reminderRoute, initial: true) { _, route in
                if !route.isEmpty {
                    selectedTab = 0
                }
            }
            .onOpenURL(perform: openWidgetRoute)
            .onChange(of: dailyRoutine.archive) { _, _ in publishWidgetSnapshot() }
            .onChange(of: wellness.snapshot) { _, _ in publishWidgetSnapshot() }
            .task(id: writebackTrigger) { await reconcileAppleHealthExports() }
            .task(id: shouldSync) {
                if shouldSync {
                    await refreshAppleHealth()
                }
            }
            .task(id: health.appleHealthBackgroundDelivery) {
                guard let enabled = health.appleHealthBackgroundDelivery else { return }
                await updateHealthObservation(enabled)
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                Task {
                    await trainingStore.loadHistory()
                    publishWidgetSnapshot()
                }
            }
    }

    /// Keeps reminders and the Live Activity in step with the routine, after rereading what widgets wrote.
    private func withRoutineSync(_ tabs: some View) -> some View {
        let evaluation = routineEvaluation
        return tabs
            .task(id: scenePhase) {
                if scenePhase == .active {
                    await refreshRoutine()
                } else if scenePhase == .background {
                    routineIsCurrent = false
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRoutineChangedExternally)
                    .receive(on: DispatchQueue.main)
            ) { _ in Task { await refreshRoutine() } }
            .task(id: routineIsCurrent ? evaluation : nil) {
                guard routineIsCurrent else { return }
                await RoutineActivitySync.update(from: evaluation, now: health.now())
            }
            .task(id: routineReminderRefresh(evaluation)) {
                guard scenario == nil, scenePhase == .active, routineIsCurrent else { return }
                await RoutineNotificationScheduler.sync(
                    config: dailyRoutine.archive.config,
                    measurements: measurements.snapshot,
                    finishedSlots: evaluation.finishedSlots,
                    now: health.now(),
                    calendar: health.calendar
                )
            }
    }

    private func openWidgetRoute(_ url: URL) {
        guard let route = TodayWidgetLink(url: url) else { return }
        if route == .training {
            fitNotes.jumpToToday()
            selectedTab = 1
        } else {
            selectedTab = 0
            if route == .checkIn {
                reminderRoute = "check-in"
            }
        }
    }
}
