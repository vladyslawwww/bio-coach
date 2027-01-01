import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AppRootView {
    private func routineReminderRefresh(_ evaluation: DailyRoutineEvaluation) -> RoutineReminderRefresh {
        RoutineReminderRefresh(
            enabled: routineReminders,
            isReady: scenePhase == .active && routineIsCurrent,
            dayID: evaluation.dayID,
            plan: RoutineReminderPlan(archive: dailyRoutine.archive, input: analyticsInput)
        )
    }

    private struct RoutineReminderRefresh: Equatable {
        let enabled: Bool
        let isReady: Bool
        let dayID: String
        let plan: RoutineReminderPlan
    }

    func withLifecycle(_ content: some View) -> some View {
        let shouldSync = scenePhase == .active && health.canRefreshAppleHealth
        return withRoutineSync(content)
            .task { await loadTrainingAndHealth() }
            .task { await coachStore.loadSavedState() }
            .onChange(of: notificationLink, initial: true) { _, link in
                openNotification(link)
            }
            .onOpenURL { url in
                if let link = SpindleLink(url: url) {
                    follow(link)
                }
            }
            .onChange(of: isEntering) { _, isEntering in
                if !isEntering, let waitingLink {
                    follow(waitingLink)
                }
            }
            .task(id: notice) { await expireNotice() }
            .onChange(of: wellness.snapshot) { _, _ in publishGlance() }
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
                NotificationCenter.default.publisher(for: .spindleWatchWorkoutSaved)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                Task {
                    await trainingStore.loadHistory()
                    publishGlance()
                }
            }
    }

    /// Keeps reminders and every other surface in step with the routine, after rereading what they wrote.
    private func withRoutineSync(_ content: some View) -> some View {
        let evaluation = routineEvaluation
        let reminders = routineReminderRefresh(evaluation)
        return content
            .task(id: scenePhase) {
                if scenePhase == .active {
                    RestTimerCenter.shared.clearIfOver()
                    await refreshRoutine()
                } else if scenePhase == .background {
                    routineIsCurrent = false
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .spindleChangedOutsideApp)
                    .receive(on: DispatchQueue.main)
            ) { _ in Task { await refreshRoutine() } }
            .onChange(of: routineIsCurrent ? evaluation : nil) { _, evaluation in
                if evaluation != nil {
                    publishGlance()
                }
            }
            .task(id: reminders) {
                guard scenario == nil, scenePhase == .active, routineIsCurrent else { return }
                await RoutineReminderScheduler.sync(
                    reminders.plan,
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
}
