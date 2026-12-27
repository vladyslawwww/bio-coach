import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension ContentView {
    private var widgetLifecycleContent: some View {
        tabView
            .environment(\.bioSensorySafe, sensorySafeMode)
            .onOpenURL(perform: openTodayWidgetLink)
            .task {
                await health.loadOnAppear()
                await refreshWorkouts()
                await refreshPlanChanges()
                hasLoadedWidgetInputs = true
                await refreshRecoveryReminders()
            }
            .onChange(of: widgetSnapshot) { _, snapshot in
                TodayWidgetSync.publish(snapshot)
            }
            .onReceive(NotificationCenter.default
                .publisher(for: UIApplication.significantTimeChangeNotification))
            { _ in
                TodayWidgetSync.publish(widgetSnapshot, refreshTimeline: true)
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                Task { await refreshWorkouts() }
            }
    }

    private var reminderInputsContent: some View {
        widgetLifecycleContent
            .onChange(of: health.todaySnapshot) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: health.manualByDayId) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: health.reviewedNutritionDayIDs) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: recoveryRemindersEnabled) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: quietStartHour) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: quietEndHour) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: discreetRecoveryPreviews) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: savedPlans) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: workouts) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
    }

    var lifecycleContent: some View {
        reminderInputsContent
            .onChange(of: activityMatches) { _, _ in
                Task { await refreshRecoveryReminders() }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderOpened),
                perform: handleReminderOpened
            )
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderSnoozed),
                perform: handleReminderSnoozed
            )
            .onReceive(
                NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderSettingsChanged)
            ) { _ in
                Task { await refreshRecoveryReminders() }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            ) { _ in
                Task { await refreshRecoveryReminders() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task {
                        await refreshWorkouts()
                        await refreshPlanChanges()
                        await refreshRecoveryReminders()
                    }
                }
            }
            .onChange(of: selectedTab) {
                selectedTabDidChange()
            }
    }

    func handleReminderOpened(_ notification: Notification) {
        selectedTab = 0
        guard let dayID = notification.userInfo?["dayID"] as? String else { return }
        Task {
            do {
                try await reminderModel.acknowledge(dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not update recovery reminder status."
            }
        }
    }

    func handleReminderSnoozed(_ notification: Notification) {
        guard let dayID = notification.userInfo?["dayID"] as? String else { return }
        Task {
            do {
                try await reminderModel.snoozed(dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not snooze this recovery reminder."
            }
        }
    }

    func selectedTabDidChange() {
        guard selectedTab == 0 || selectedTab == 3 else { return }
        Task {
            await refreshWorkouts()
            await refreshPlanChanges()
            await refreshRecoveryReminders()
        }
    }
}
