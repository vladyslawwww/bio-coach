import SpindleAnalytics
import SwiftUI

extension AppRootView {
    @ViewBuilder
    func sheetContent(_ item: SpindleSheet, executor: SpindleAppToolExecutor) -> some View {
        switch item {
        case .checkIn, .body, .food, .water, .caffeine, .supplements, .lifestyle: logSheet(item)
        case .routine: RoutineScheduleSheet(dailyRoutine: dailyRoutine)
        case .routines: routinesSheet
        case .gyms: FitNotesGymProfilesSheet(store: trainingStore, askClew: { askClew($0) })
        case .awards:
            ProgressMilestonesSheet(
                milestones: executor.progressMilestones(),
                weeklyGoal: dailyRoutine.archive.config.pillarThresholds.weeklyWorkoutTarget
            )
        case .settings:
            MinimalHealthSettingsSheet(
                health: health,
                measurements: measurements,
                appearance: $appearance,
                sensorySafeMode: $sensorySafeMode,
                onOpenSetup: {
                    sheet = nil
                    showsClewSetup = true
                }
            )
        case .clewSettings: ClewSettingsSheet(store: clewStore, voice: voice)
        case let .analytics(lens): analyticsSheet(lens)
        }
    }

    @ViewBuilder
    private func logSheet(_ item: SpindleSheet) -> some View {
        switch item {
        case .body:
            BodyMetricsSheet(measurements: measurements, health: health, goal: goals.result) { notice = $0 }
        case .food: QuickNutritionSheet(health: health) { notice = $0 }
        case .water: HydrationSheet(wellness: wellness)
        case .caffeine: CaffeineSheet(wellness: wellness)
        case .supplements: SupplementStackSheet(wellness: wellness)
        case .lifestyle:
            NavigationStack {
                LifestyleLogView().toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } }
                }
            }
        default: SpindleCheckInSheet(health: health) { notice = $0 }
        }
    }

    private var routinesSheet: some View {
        FitNotesRoutinesSheet(
            fitNotes: fitNotes,
            defaultMVSMinutes: dailyRoutine.archive.config.preferredMVSMinutes
        ) { routine, isMinimum in
            openTraining()
            fitNotes.startRoutine(
                routine,
                on: fitNotes.selectedDate,
                replaceExisting: isMinimum,
                isMinimumViableSession: isMinimum
            )
        }
    }

    private func analyticsSheet(_ lens: AnalyticsLens) -> some View {
        AnalyticsExplorerView(
            initialLens: lens,
            trainingStore: trainingStore,
            health: health,
            wellness: wellness,
            measurements: measurements,
            cardio: cardio,
            goal: goals.result,
            onAskClew: { askClew($0) }
        )
    }
}
