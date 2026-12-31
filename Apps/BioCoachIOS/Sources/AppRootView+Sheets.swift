import BioCoachAnalytics
import SwiftUI

extension AppRootView {
    @ViewBuilder
    func sheetContent(_ item: SpindleSheet, executor: BioCoachAppToolExecutor) -> some View {
        switch item {
        case .checkIn, .body, .food, .water, .caffeine, .supplements, .lifestyle: logSheet(item)
        case .routine: RoutineScheduleSheet(dailyRoutine: dailyRoutine)
        case .routines: routinesSheet
        case .gyms: FitNotesGymProfilesSheet(store: trainingStore, askCoach: { askCoach($0) })
        case .awards:
            ProgressMilestonesSheet(milestones: executor.progressMilestones(), goals: goals)
        case .settings:
            MinimalHealthSettingsSheet(
                health: health,
                measurements: measurements,
                appearance: $appearance,
                sensorySafeMode: $sensorySafeMode,
                onOpenSetup: {
                    sheet = nil
                    showsCoachSetup = true
                }
            )
        case .coachSettings: CoachSettingsSheet(store: coachStore, voice: voice)
        case let .analytics(lens): analyticsSheet(lens)
        }
    }

    @ViewBuilder
    private func logSheet(_ item: SpindleSheet) -> some View {
        switch item {
        case .body:
            BodyMetricsSheet(measurements: measurements, health: health, goals: goals) { notice = $0 }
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
            goals: goals,
            onAskCoach: { askCoach($0) }
        )
    }
}
