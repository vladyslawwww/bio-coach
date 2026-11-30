import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension BioCoachIOSApp {
    @ViewBuilder
    func rootContent() -> some View {
        if launchScenario == nil {
            let healthStore = makeHealthStore()
            IntakeGateView(
                profileID: "primary",
                store: .local,
                healthStore: healthStore,
                requiresSourceSetup: true
            ) { starterWeek in
                ContentView(
                    initialScenario: .empty,
                    health: healthStore,
                    loadsDeviceWorkouts: true,
                    starterWeek: starterWeek
                )
            }
            .task { watchReceiver.activate() }
        } else {
            let planRepository: (any ActivityPlanStoring)? = switch launchScenario {
            case .some(.missedSessionRecovery): Self.missedSessionRecoveryRepository
            case .some(.todayPlannedActivity): AppLaunchRepositories.todayPlanRepository
            case .some(.planChanged): Self.planChangeSummaryRepository
            case .some(.calendarStarterWeek): ActivityPlanRepository(file: nil)
            default: nil
            }
            ContentView(
                initialScenario: launchScenario ?? .empty,
                health: makeHealthStore(),
                loadsDeviceWorkouts: false,
                starterWeek: syntheticStarterWeek,
                planRepository: planRepository,
                initialActivityPlans: syntheticRecoveryPlans
            )
        }
    }

    var syntheticStarterWeek: StarterWeek? {
        guard
            launchScenario == .starterWeek || launchScenario == .starterWeekPlan ||
            launchScenario == .calendarStarterWeek else { return nil }
        return StarterWeek(sessions: [
            StarterWeekSession(
                id: 0,
                dayLabel: "Monday",
                focus: "Full body · strength",
                exerciseName: "Goblet Squat",
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            ),
            StarterWeekSession(
                id: 1,
                dayLabel: "Thursday",
                focus: "Full body · practice",
                exerciseName: "Dumbbell Row",
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            ),
        ])
    }

    var syntheticRecoveryPlans: [PlannedActivityBlock] {
        if launchScenario == .adhdLowEnergy {
            let start = AppLaunchScenario.fixtureDayStart.addingTimeInterval(20 * 3600)
            return [PlannedActivityBlock(
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600)
            )]
        }
        if launchScenario == .shortNightWindDown {
            let start = AppLaunchScenario.fixtureDayStart
            return [
                PlannedActivityBlock(
                    activityKind: .gym,
                    startDate: start.addingTimeInterval(20 * 3600),
                    endDate: start.addingTimeInterval(21 * 3600)
                ),
                PlannedActivityBlock(
                    activityKind: .walk,
                    startDate: start.addingTimeInterval(22.5 * 3600),
                    endDate: start.addingTimeInterval(22.75 * 3600)
                ),
            ]
        }
        guard launchScenario == .missedSessionRecovery else { return [] }
        let start = AppLaunchScenario.fixtureDayStart
        let bytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        return [PlannedActivityBlock(
            id: UUID(uuid: bytes),
            activityKind: .gym,
            startDate: start,
            endDate: start.addingTimeInterval(3600),
            createdAt: start
        )]
    }

    func makeHealthStore() -> HealthStore {
        #if DEBUG
            if let launchScenario {
                return HealthStore.makeForScenario(launchScenario)
            }
        #endif
        return HealthStore.makeLive()
    }
}
