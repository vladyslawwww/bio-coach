import BioCoachDomain
import SwiftUI

extension MainTabsView {
    private var routineReminderRefresh: RoutineReminderRefresh {
        RoutineReminderRefresh(
            enabled: routineReminders,
            isActive: scenePhase == .active,
            config: dailyRoutine.archive.config,
            measurements: measurements.snapshot
        )
    }

    private struct RoutineReminderRefresh: Equatable {
        let enabled: Bool
        let isActive: Bool
        let config: DailyRoutineConfig
        let measurements: MeasurementCheckInSnapshot
    }

    func withTabLifecycle(_ tabs: some View) -> some View {
        let shouldSync = scenePhase == .active && health.canRefreshAppleHealth
        return tabs
            .task { await loadTrainingAndHealth() }
            .task(id: routineReminderRefresh) {
                guard scenario == nil, scenePhase == .active else { return }
                await RoutineNotificationScheduler.sync(
                    config: dailyRoutine.archive.config,
                    measurements: measurements.snapshot,
                    now: health.now(),
                    calendar: health.calendar
                )
            }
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
