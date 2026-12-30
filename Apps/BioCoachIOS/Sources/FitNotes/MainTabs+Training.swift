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
        let now = Date()
        let hasWorkout = trainingStore.state.history.contains {
            Calendar.current.isDate($0.startedAt, inSameDayAs: now)
        }
        let snapshot = TodayWidgetSnapshot(
            date: now,
            calendar: .current,
            hasCheckIn: health.todaySnapshot?.mood != nil,
            hasWorkout: hasWorkout
        )
        TodayWidgetSync.publish(snapshot)
    }

    func syncWeighInsIfNeeded(active: Bool) async {
        guard active else { return }
        await measurements.syncWeighIns(from: health.dataSource, through: health.now())
    }
}
