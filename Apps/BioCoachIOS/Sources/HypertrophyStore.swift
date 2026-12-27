import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation
import OSLog
import SwiftUI

/// Coordinates serialized transactional mesocycle persistence, microcycle biofeedback, and volume reports.
@MainActor
final class HypertrophyStore: ObservableObject {
    struct PlannedSessionContext: Equatable {
        let template: MesocycleSplitTemplate
        let planID: UUID
        let week: Int
        let dayIndex: Int
    }

    static let localRepository = FileMesocycleRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/mesocycle.json")
    )

    @Published private(set) var mesocycle: MesocyclePlan?
    @Published var latestAdjustments: [MesocycleWeekAdjustment] = []
    @Published var earlyDeloadRecommended = false
    @Published private(set) var isPersisting = false
    @Published var persistenceError: String?
    @Published var selectedFeedbackMuscle: MuscleGroup?
    @Published var sessionFeedback: [MuscleGroup: MuscleBiofeedback] = [:]

    private(set) var activePlannedContext: PlannedSessionContext?
    var microcycleFeedback: [MuscleGroup: MuscleBiofeedback] = [:]
    private var pendingMutationCount = 0
    private var lastMutationTask: Task<Void, Never>?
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
            template: plan.template,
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
        let focus = focusMuscle.map { [$0] } ?? []
        return await enqueuePlanMutation { current in
            let next: MesocyclePlan = if let existing = current, !restart, !existing.isCompleted {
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
            let blockReset = restart || current?.template != template || (current?.isCompleted ?? true)
            return (next, blockReset)
        }
    }

    @discardableResult
    func clearMesocycle() async -> Bool {
        let cleared = await enqueuePlanMutation { _ in (nil, true) }
        if cleared {
            clearActivePlannedSession()
        }
        return cleared
    }

    @discardableResult
    func advanceWeek(now: Date = Date()) async -> Bool {
        let advanced = await enqueuePlanMutation { current in
            guard let plan = current else {
                return (nil, false)
            }
            let next = MesocycleEngine.advanceWeek(
                plan: plan,
                adjustments: self.latestAdjustments,
                triggerEarlyDeload: self.earlyDeloadRecommended
            )
            return (next, true)
        }
        if advanced {
            clearActivePlannedSession()
        }
        return advanced
    }

    func swapPlannedExercise(dayIndex: Int, slotID: String, replacement: ExerciseDefinition) async {
        _ = await enqueuePlanMutation { current in
            guard let plan = current else {
                return (nil, false)
            }
            let updated = MesocycleEngine.swapExercise(
                in: plan,
                dayIndex: dayIndex,
                slotID: slotID,
                replacement: replacement
            )
            return (updated, false)
        }
    }

    func weeklyReport(sessions: [WorkoutSession], now: Date = Date()) -> HypertrophyWeeklyReport {
        HypertrophyVolumeEngine.summarize(sessions: sessions, referenceDate: now)
    }

    /// Serializes every repository write against the latest committed `mesocycle` to avoid lost updates.
    func enqueuePlanMutation(
        _ transform: @escaping @MainActor (MesocyclePlan?) -> (plan: MesocyclePlan?, resetFeedback: Bool)
    ) async -> Bool {
        pendingMutationCount += 1
        isPersisting = true
        let previous = lastMutationTask
        var outcome = false
        let currentTask = Task { @MainActor in
            await previous?.value
            let result = transform(mesocycle)
            do {
                try await repository.save(result.plan)
                persistenceError = nil
                if result.resetFeedback {
                    resetMicrocycleFeedback()
                }
                mesocycle = result.plan
                outcome = true
            } catch {
                logger.error("Mesocycle save failed: \(error.localizedDescription, privacy: .public)")
                persistenceError = "Could not save mesocycle changes. Previous block kept."
                outcome = false
            }
            pendingMutationCount = max(0, pendingMutationCount - 1)
            isPersisting = pendingMutationCount > 0
        }
        lastMutationTask = currentTask
        await currentTask.value
        return outcome
    }
}
