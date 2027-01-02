import SpindleAnalytics
import SpindleClew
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
            cardio: cardio.sessions,
            referenceDate: health.now(),
            calendar: health.calendar
        )
    }

    var dailyNumbers: DailyNumbers {
        DailyNumbers(input: analyticsInput, goals: dailyRoutine.archive.config.pillarThresholds)
    }

    var routineEvaluation: DailyRoutineEvaluation {
        DailyRoutineEvaluator.evaluate(archive: dailyRoutine.archive, input: analyticsInput)
    }

    func loadTrainingAndHealth() async {
        clewStore.onTrainingStyleChanged = { [fitNotes] updated in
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
        await refreshCardio()
        hasLoadedRoutine = true
        // Loading takes a while. Something may have been finished outside the app since.
        await refreshRoutine()
        clewStore.hasLoadedRecords = true
    }

    private func refreshCardio() async {
        do {
            try await cardio.refresh()
        } catch {
            notice = "Could not load your cardio sessions."
        }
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
