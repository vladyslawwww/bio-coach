import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation
import OSLog
import SwiftUI

/// Coordinates active mesocycle persistence, RP biofeedback, and weekly volume landmark reports.
@MainActor
final class HypertrophyStore: ObservableObject {
    static let localRepository = FileMesocycleRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/mesocycle.json")
    )

    @Published var mesocycle: MesocyclePlan?
    @Published var latestAdjustments: [MesocycleWeekAdjustment] = []
    @Published var pump = 3
    @Published var jointPain = 1
    @Published var workload = 2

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
        } catch {
            logger.error("Mesocycle load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func saveNewMesocycle(
        template: MesocycleSplitTemplate,
        totalWeeks: Int,
        focusMuscle: MuscleGroup?,
        now: Date = Date()
    ) async {
        let focus = focusMuscle.map { [$0] } ?? []
        let plan = MesocycleEngine.buildPlan(
            template: template,
            totalWeeks: totalWeeks,
            focusMuscles: focus,
            createdAt: now
        )
        mesocycle = plan
        latestAdjustments = []
        await persist(plan)
    }

    func clearMesocycle() async {
        mesocycle = nil
        latestAdjustments = []
        await persist(nil)
    }

    func advanceWeek(sessions: [WorkoutSession], now: Date = Date()) async {
        guard let plan = mesocycle else {
            return
        }
        let earlyDeload = MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(
            adjustments: latestAdjustments
        )
        let nextPlan = MesocycleEngine.advanceWeek(
            plan: plan,
            adjustments: latestAdjustments,
            triggerEarlyDeload: earlyDeload
        )
        mesocycle = nextPlan
        latestAdjustments = []
        await persist(nextPlan)
    }

    func recordSessionBiofeedback(
        session: WorkoutSession,
        history: [WorkoutSession],
        soreness: Int,
        now: Date = Date()
    ) async {
        let report = HypertrophyVolumeEngine.summarize(sessions: history, referenceDate: now)
        let trainedMuscles = Set(session.sets.compactMap { set in
            set.muscleGroup ?? ExerciseCatalog.match(name: set.exerciseName)?.primaryMuscle
        })
        let normalizedSoreness = min(max(soreness, 1), 4)
        let feedback = trainedMuscles.sorted { $0.rawValue < $1.rawValue }.map { muscle in
            MuscleBiofeedback(
                muscleGroup: muscle,
                soreness: normalizedSoreness,
                pump: pump,
                jointPain: jointPain,
                workload: workload
            )
        }
        latestAdjustments = MesocycleAutoregulationEngine.evaluate(
            feedback: feedback,
            weeklySetsByMuscle: report.effectiveSetsByMuscle
        )
        if let plan = mesocycle {
            let advanced = MesocycleEngine.advanceDay(in: plan)
            mesocycle = advanced
            await persist(advanced)
        }
    }

    func weeklyReport(sessions: [WorkoutSession], now: Date = Date()) -> HypertrophyWeeklyReport {
        HypertrophyVolumeEngine.summarize(sessions: sessions, referenceDate: now)
    }

    private func persist(_ plan: MesocyclePlan?) async {
        do {
            try await repository.save(plan)
        } catch {
            logger.error("Mesocycle save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
