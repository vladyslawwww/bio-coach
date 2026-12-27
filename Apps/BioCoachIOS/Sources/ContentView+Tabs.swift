import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension ContentView {
    var tabView: some View {
        let releaseProofNow = scenario.releaseProofReferenceDate
        return TabView(selection: $selectedTab) {
            todayDashboard
                .tabItem { Label("Today", systemImage: "gauge") }
                .tag(0)
            HealthView(
                store: health,
                workouts: workouts,
                historySnapshots: snapshots,
                showsCheckIn: $showsCheckIn
            )
                .tabItem { Label("Health", systemImage: "heart") }
                .tag(1)
            TrainingView(
                store: trainingStore,
                starterRecommendation: starterWeek?.nextSession?.recommendation,
                onWorkoutSaved: { Task { await refreshWorkouts() } }
            )
            .tabItem { Label("Training", systemImage: "dumbbell") }
            .tag(2)
            NavigationStack {
                CalendarPlanView(
                    persists: scenario != .missedSessionRecovery && !scenario.isReleaseProof,
                    startsOffline: scenario == .missedSessionRecovery,
                    workouts: workouts + snapshots.flatMap(\.workouts),
                    importedActivities: snapshots.flatMap(\.importedActivities),
                    starterWeek: starterWeek,
                    repository: planRepository,
                    initialPlans: initialActivityPlans,
                    routineRepository: scenario.isReleaseProof
                        ? WellnessRoutineRepository(file: nil)
                        : nil,
                    preferenceRepository: scenario.isReleaseProof
                        ? CoachPreferenceRepository(file: nil)
                        : .local,
                    calendarSource: calendarSource,
                    selectedCalendarIds: scenario.isReleaseProof ? ["release-proof-work"] : [],
                    initialTargetCalendarId: scenario.isReleaseProof ? "release-proof-work" : nil,
                    initialAvailability: scenario.releaseProofAvailability,
                    now: { releaseProofNow ?? Date() },
                    sleep: snapshots.compactMap(\.sleep).last,
                    sleepEvidenceDay: snapshots.last(where: { $0.sleep != nil })?.day,
                    onOpenTraining: { selectedTab = 2 },
                    onPlanChanges: {
                        Task {
                            await refreshPlanChanges()
                            await refreshRecoveryReminders()
                        }
                    }
                )
            }
            .tabItem { Label("Plan", systemImage: "calendar") }
            .tag(3)
        }
        .tint(BioColor.strength)
    }

    var todayDashboard: some View {
        let todaysPlans = savedPlans.filter {
            health.calendar.isDate($0.startDate, inSameDayAs: health.now())
        }
        return DashboardView(
            scenario: $scenario,
            selectedTab: $selectedTab,
            snapshots: snapshots,
            starterWeek: starterWeek,
            trainingStore: trainingStore,
            activityPlans: savedPlans,
            todayPlans: todaysPlans,
            planChanges: planChanges,
            activityMatches: activityMatches,
            canUndoPlanChange: canUndoPlanChange,
            onUndoPlanChange: undoPlanChange,
            wellnessStore: wellness,
            recoveryActions: RecoveryReminderActionsPresentation(
                actions: reminderModel.actions,
                onOpen: openRecoveryAction,
                onSkip: skipRecoveryAction
            ),
            hasSavedCheckIn: health.hasSavedManualCheckIn,
            onQuickCheckIn: {
                selectedTab = 1
                showsCheckIn = true
            }
        )
    }
}
