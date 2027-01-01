import SpindleAnalytics
import SpindleCoach
import SpindleDomain
import SpindlePersistence
import SwiftUI

extension AppRootView {
    var analyticsInput: HistoricalAnalytics3DEngine.Input {
        HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: health.now(),
            calendar: health.calendar
        )
    }

    var dailyNumbers: DailyNumbers {
        DailyNumbers(input: analyticsInput)
    }

    var routineEvaluation: DailyRoutineEvaluation {
        DailyRoutineEvaluator.evaluate(archive: dailyRoutine.archive, input: analyticsInput)
    }

    func loadTrainingAndHealth() async {
        coachStore.onTrainingStyleChanged = { [fitNotes] updated in
            fitNotes.applyTrainingStyle(updated)
        }
        await goals.refresh()
        await fitNotes.loadRoutines()
        do {
            if let savedStyle = try await styleRepository.load() {
                fitNotes.applyTrainingStyle(savedStyle)
            }
        } catch {}
        await trainingStore.loadHistory()
        await health.loadOnAppear()
        await wellness.refresh()
        await measurements.refresh()
        await dailyRoutine.refresh()
        hasLoadedRoutine = true
        routineIsCurrent = true
        publishWidgetSnapshot()
    }

    /// Picks up steps finished from a widget or Live Activity before anything is synced back to them.
    func refreshRoutine() async {
        guard hasLoadedRoutine else { return }
        await dailyRoutine.refresh()
        await wellness.refresh()
        routineIsCurrent = true
    }

    func publishWidgetSnapshot() {
        let now = health.now()
        let hasWorkout = trainingStore.state.history.contains {
            Calendar.current.isDate($0.startedAt, inSameDayAs: now)
        }
        var snapshot = TodayWidgetSnapshot(
            date: now,
            calendar: .current,
            hasCheckIn: health.todaySnapshot?.mood != nil,
            hasWorkout: hasWorkout
        )
        let input = analyticsInput
        let routine = routineEvaluation
        let pillars = PillarCalendarEngine.range(
            from: now, to: now, input: input, thresholds: dailyRoutine.archive.config.pillarThresholds
        ).first?.pillars.map(\.status.isMetOrProtected) ?? []
        snapshot.summary = .init(
            steps: routine.dueItems(for: routine.activeSlot).map {
                .init(id: $0.id, title: $0.item.kind.defaultTitle)
            },
            pillarStatuses: pillars,
            streakWeeks: ProgressMilestones(input: input).tracks.first { $0.id == "training" }?
                .streak(workoutDaysPerWeek: goals.current.workoutDaysPerWeek ?? 4).current ?? 0
        )
        TodayWidgetSync.publish(snapshot)
    }
}
