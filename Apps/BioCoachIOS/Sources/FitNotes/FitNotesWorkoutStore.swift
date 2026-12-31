import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

/// Manages FitNotes-style daily workout logging, routines, and rest timer on top of `TrainingSessionStore`.
@MainActor
final class FitNotesWorkoutStore: ObservableObject {
    @Published var selectedDate: Date
    @Published var routines: [WorkoutRoutine] = []
    @Published var queuedByDay: [String: [WorkoutRoutineExercise]] = [:]
    @Published var mvsDays: Set<String> = []
    @Published var restTimer: RestTimer?
    @Published var trainingStyle: TrainingStylePreferences = .standard
    @Published var defaultRestSeconds: Int = 90
    @Published var statusNotice: String?
    /// True while an exercise is open, so a link from outside does not throw away a half-entered set.
    @Published var isLoggingExercise = false

    let routineRepository: any WorkoutRoutineRepositoryProtocol
    let calendar: Calendar
    /// The app clock, so demo data and the training list agree on which day is today.
    let now: () -> Date

    init(
        routineRepository: (any WorkoutRoutineRepositoryProtocol)? = nil,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.routineRepository = routineRepository ?? Self.defaultRepository()
        self.calendar = calendar
        self.now = now
        selectedDate = now()
    }

    private static func defaultRepository() -> any WorkoutRoutineRepositoryProtocol {
        if let scenario = AppLaunchScenario.current(), scenario != .empty {
            return InMemoryWorkoutRoutineRepository(initial: WorkoutRoutine.starterPresets(now: Date()))
        }
        return FileWorkoutRoutineRepository.local
    }

    func loadRoutines() async {
        do {
            let loaded = try await routineRepository.loadAll()
            if loaded.isEmpty {
                let presets = WorkoutRoutine.starterPresets(now: Date())
                try await routineRepository.replaceAll(presets)
                routines = presets
            } else {
                routines = loaded
            }
        } catch {
            routines = WorkoutRoutine.starterPresets(now: Date())
        }
    }

    func dayKey(for date: Date) -> String {
        DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
    }

    func shiftDay(by offset: Int) {
        if let shifted = calendar.date(byAdding: .day, value: offset, to: selectedDate) {
            selectedDate = shifted
        }
    }

    func jumpToToday() {
        selectedDate = now()
    }

    var isSelectedToday: Bool {
        calendar.isDate(selectedDate, inSameDayAs: now())
    }

    func applyTrainingStyle(_ style: TrainingStylePreferences) {
        trainingStyle = style
        defaultRestSeconds = style.defaultRestSeconds
    }

    func dayGroups(for date: Date, history: [WorkoutSession]) -> [FitNotesExerciseGroup] {
        FitNotesDayGrouper.buildGroups(
            for: date,
            history: history,
            queued: queuedByDay[dayKey(for: date)] ?? [],
            defaultRestSeconds: defaultRestSeconds,
            calendar: calendar
        )
    }
}
