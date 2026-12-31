import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

extension MainTabsView {
    var dailyMotivation: DailyMotivationSnapshot {
        .build(input: .init(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: health.now(),
            calendar: health.calendar
        ), goals: goals.current)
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
        publishWidgetSnapshot()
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
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: now,
            calendar: health.calendar
        )
        let routine = DailyRoutineEvaluator.evaluate(archive: dailyRoutine.archive, input: input)
        let pillars = PillarCalendarEngine.range(
            from: now, to: now, input: input, thresholds: dailyRoutine.archive.config.pillarThresholds
        ).first?.pillars.map(\.status.isMetOrProtected) ?? []
        snapshot.summary = .init(
            steps: routine.dueItems(for: routine.activeSlot).map {
                .init(id: $0.id, title: $0.item.kind.defaultTitle)
            },
            pillarStatuses: pillars,
            streakWeeks: dailyMotivation.trainingStreakWeeks
        )
        TodayWidgetSync.publish(snapshot)
    }
}
