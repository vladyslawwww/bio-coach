import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension AppRootView {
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

    func withLifecycle(_ content: some View) -> some View {
        let shouldSync = scenePhase == .active && health.canRefreshAppleHealth
        return withRoutineSync(content)
            .task { await loadTrainingAndHealth() }
            .task { await coachStore.loadSavedState() }
            .onChange(of: reminderRoute, initial: true) { _, route in
                openReminder(route)
            }
            .onOpenURL(perform: openWidgetRoute)
            .task(id: notice) { await expireNotice() }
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
    private func withRoutineSync(_ content: some View) -> some View {
        let evaluation = routineEvaluation
        return content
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

    /// Reads the notice out, then clears it so an old result never sits above the day.
    private func expireNotice() async {
        guard let notice else { return }
        AccessibilityNotification.Announcement(notice).post()
        do {
            try await Task.sleep(for: .seconds(6))
        } catch {
            return
        }
        self.notice = nil
    }

    private func openWidgetRoute(_ url: URL) {
        guard let route = TodayWidgetLink(url: url) else { return }
        sheet = nil
        switch route {
        case .training:
            openTraining()
        case .checkIn:
            path = []
            sheet = .checkIn
        case .today:
            path = []
        }
    }

    /// Reminders name either a sheet to open or a part of the day, which shows the list of what is left.
    private func openReminder(_ route: String) {
        guard !route.isEmpty else { return }
        path = []
        switch route {
        case "measurements": sheet = .body
        case "check-in": sheet = .checkIn
        default: showsList = true
        }
        reminderRoute = ""
    }
}
