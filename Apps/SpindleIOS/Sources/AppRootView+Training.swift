import SpindleAnalytics
import SpindleCoach
import SpindleDomain
import SpindlePersistence
import SpindleSync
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
        let savedTaps = await WatchLink.shared.savedTaps()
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
        savedWatchTaps = savedTaps
        routineIsCurrent = true
        publishGlance()
    }

    /// Picks up what was finished outside the app before anything is synced back.
    func refreshRoutine() async {
        guard hasLoadedRoutine else { return }
        let savedTaps = await WatchLink.shared.savedTaps()
        await dailyRoutine.refresh()
        await wellness.refresh()
        await trainingStore.loadHistory()
        // Rereads can overlap. Keep the newest taps.
        if let savedTaps, savedTaps.follows(savedWatchTaps ?? []) {
            savedWatchTaps = savedTaps
        }
        routineIsCurrent = true
        publishGlance()
    }
}
