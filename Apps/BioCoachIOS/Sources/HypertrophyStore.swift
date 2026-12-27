import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation
import OSLog
import SwiftUI

/// Coordinates transactional mesocycle persistence, per-muscle microcycle biofeedback, and volume reports.
@MainActor
final class HypertrophyStore: ObservableObject {
    struct PlannedSessionContext: Equatable {
        let planID: UUID
        let week: Int
        let dayIndex: Int
    }

    static let localRepository = FileMesocycleRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/mesocycle.json")
    )

    @Published private(set) var mesocycle: MesocyclePlan?
    @Published private(set) var latestAdjustments: [MesocycleWeekAdjustment] = []
    @Published private(set) var earlyDeloadRecommended = false
    @Published private(set) var isPersisting = false
    @Published var persistenceError: String?
    @Published var selectedFeedbackMuscle: MuscleGroup?
    @Published var sessionFeedback: [MuscleGroup: MuscleBiofeedback] = [:]

    private(set) var activePlannedContext: PlannedSessionContext?
    private var microcycleFeedback: [MuscleGroup: MuscleBiofeedback] = [:]
    private let repository: any MesocycleRepositoryProtocol
    private let logger = Logger(subsystem: "dev.biocoach.ios", category: "hypertrophy")

    init(
        scenario: AppLaunchScenario = .empty,
        repository: (any MesocycleRepositoryProtocol)? = nil
    ) {
        if let repository {
            self.repository = repository
        } else if scenario == .empty {
            self.repository = Self.localRepository
        } else {
            self.repository = InMemoryMesocycleRepository()
        }
    }

    func load() async {
        do {
            mesocycle = try await repository.load()
            persistenceError = nil
        } catch {
            logger.error("Mesocycle load failed: \(error.localizedDescription, privacy: .public)")
            persistenceError = "Could not load your saved mesocycle."
        }
    }

    func beginPlannedSession(day: MesocycleDay) {
        guard let plan = mesocycle else {
            activePlannedContext = nil
            return
        }
        activePlannedContext = PlannedSessionContext(
            planID: plan.id,
            week: plan.currentWeek,
            dayIndex: day.dayIndex
        )
    }

    func clearActivePlannedSession() {
        activePlannedContext = nil
        sessionFeedback = [:]
        selectedFeedbackMuscle = nil
    }

    @discardableResult
    func saveMesocycle(
        template: MesocycleSplitTemplate,
        totalWeeks: Int,
        focusMuscle: MuscleGroup?,
        restart: Bool = false,
        now: Date = Date()
    ) async -> Bool {
        guard !isPersisting else {
            return false
        }
        let focus = focusMuscle.map { [$0] } ?? []
        let candidate: MesocyclePlan = if let existing = mesocycle, !restart, !existing.isCompleted {
            MesocycleEngine.updateSettings(
                plan: existing,
                template: template,
                totalWeeks: totalWeeks,
                focusMuscles: focus,
                createdAt: now
            )
        } else {
            MesocycleEngine.buildPlan(
                template: template,
                totalWeeks: totalWeeks,
                focusMuscles: focus,
                createdAt: now
            )
        }
        guard await commitPlan(candidate) else {
            return false
        }
        if restart || mesocycle?.template != template {
            microcycleFeedback = [:]
            latestAdjustments = []
            earlyDeloadRecommended = false
        }
        return true
    }

    @discardableResult
    func clearMesocycle() async -> Bool {
        guard !isPersisting, await commitPlan(nil) else {
            return false
        }
        microcycleFeedback = [:]
        latestAdjustments = []
        earlyDeloadRecommended = false
        clearActivePlannedSession()
        return true
    }

    @discardableResult
    func advanceWeek(now: Date = Date()) async -> Bool {
        guard !isPersisting, let plan = mesocycle else {
            return false
        }
        let nextPlan = MesocycleEngine.advanceWeek(
            plan: plan,
            adjustments: latestAdjustments,
            triggerEarlyDeload: earlyDeloadRecommended
        )
        guard await commitPlan(nextPlan) else {
            return false
        }
        microcycleFeedback = [:]
        latestAdjustments = []
        earlyDeloadRecommended = false
        clearActivePlannedSession()
        return true
    }

    func swapPlannedExercise(dayIndex: Int, slotID: String, replacement: ExerciseDefinition) async {
        guard !isPersisting, let plan = mesocycle else {
            return
        }
        let updated = MesocycleEngine.swapExercise(
            in: plan,
            dayIndex: dayIndex,
            slotID: slotID,
            replacement: replacement
        )
        _ = await commitPlan(updated)
    }

    func weeklyReport(sessions: [WorkoutSession], now: Date = Date()) -> HypertrophyWeeklyReport {
        HypertrophyVolumeEngine.summarize(sessions: sessions, referenceDate: now)
    }

    func commitPlan(_ candidate: MesocyclePlan?) async -> Bool {
        isPersisting = true
        defer { isPersisting = false }
        do {
            try await repository.save(candidate)
            mesocycle = candidate
            persistenceError = nil
            return true
        } catch {
            logger.error("Mesocycle save failed: \(error.localizedDescription, privacy: .public)")
            persistenceError = "Could not save mesocycle changes. Previous block kept."
            return false
        }
    }

    func mergeMicrocycleFeedback(
        _ entries: [MuscleBiofeedback],
        weeklySets: [MuscleGroup: Double]
    ) {
        for entry in entries {
            microcycleFeedback[entry.muscleGroup] = entry
        }
        let ordered = microcycleFeedback.values.sorted { $0.muscleGroup.rawValue < $1.muscleGroup.rawValue }
        latestAdjustments = MesocycleAutoregulationEngine.evaluate(
            feedback: ordered,
            weeklySetsByMuscle: weeklySets
        )
        earlyDeloadRecommended = MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(
            adjustments: latestAdjustments
        )
    }
}
