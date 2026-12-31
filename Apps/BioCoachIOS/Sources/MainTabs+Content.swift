import BioCoachAnalytics
import SwiftUI

extension MainTabsView {
    func tabBarContent(
        executor: BioCoachAppToolExecutor,
        motivation: DailyMotivationSnapshot,
        milestones: ProgressMilestones
    ) -> some View {
        TabView(selection: $selectedTab) {
            TodayView(
                health: health,
                wellness: wellness,
                measurements: measurements,
                dailyRoutine: dailyRoutine,
                trainingStore: trainingStore,
                goals: goals,
                milestones: milestones,
                onOpenTrain: {
                    fitNotes.jumpToToday()
                    selectedTab = 1
                },
                onOpenAnalytics: { lens in analyticsSheetLens = lens },
                onOpenMilestones: { showMilestones = true },
                onOpenSetup: { showsCoachSetup = true }
            )
            .tabItem { Label("Today", systemImage: "sun.horizon.fill") }
            .tag(0)

            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                motivation: motivation,
                preferredMVSMinutes: dailyRoutine.archive.config.preferredMVSMinutes,
                onWorkoutSaved: {
                    publishWidgetSnapshot()
                    if scenario == nil {
                        Task { await CoachProactiveNotifications.evaluate(health: health) }
                    }
                },
                onOpenAnalytics: { analyticsSheetLens = .training },
                onOpenMilestones: { showMilestones = true },
                askCoach: { prompt in
                    coachStore.pendingPromptDraft = prompt
                    selectedTab = 2
                }
            )
            .tabItem { Label("Train", systemImage: "dumbbell.fill") }
            .tag(1)

            coachTab(executor: executor)

            healthTab(motivation: motivation)
        }
    }

    private func coachTab(executor: BioCoachAppToolExecutor) -> some View {
        CoachChatView(
            store: coachStore,
            voice: voice,
            executor: executor,
            onOpenSetup: { showsCoachSetup = true }
        )
        .tabItem { Label("Coach", systemImage: "sparkles") }
        .tag(2)
    }

    private func healthTab(motivation: DailyMotivationSnapshot) -> some View {
        MinimalHealthView(
            health: health,
            wellness: wellness,
            measurements: measurements,
            goals: goals,
            motivation: motivation,
            sensorySafeMode: $sensorySafeMode,
            onOpenAnalytics: { lens in analyticsSheetLens = lens },
            onOpenMilestones: { showMilestones = true },
            onOpenSetup: { showsCoachSetup = true }
        )
        .tabItem { Label("Health", systemImage: "heart.fill") }
        .tag(3)
    }
}
