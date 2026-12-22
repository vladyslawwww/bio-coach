import BioCoachDomain
import BioCoachPersistence
import SwiftUI

#if DEBUG
    extension BioCoachIOSApp {
        @ViewBuilder
        func intakeScenarioContent(_ scenario: AppLaunchScenario?) -> some View {
            let answers = intakeScenarioAnswers(scenario)
            let sharedHealthStore: HealthStore? = if scenario == .releaseProof {
                HealthStore.makeForScenario(.releaseProof)
            } else if scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied {
                HealthStore.makeForScenario(scenario ?? .intake)
            } else {
                nil
            }
            IntakeGateView(
                profileID: "synthetic-intake-profile",
                store: IntakeDraftStore(file: nil),
                healthStore: sharedHealthStore,
                requiresSourceSetup: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied,
                starterWeekRepository: InMemoryStarterWeekRepository(),
                initialAnswers: answers,
                isOffline: scenario == .intakeOffline,
                startsWithLoadError: scenario == .intakeError
            ) { starterWeek in
                ContentView(
                    initialScenario: scenario == .releaseProof ? .releaseProof : .empty,
                    health: sharedHealthStore ?? HealthStore.makeForScenario(.empty),
                    loadsDeviceWorkouts: false,
                    starterWeek: starterWeek,
                    planRepository: scenario == .releaseProof
                        ? Self.releaseProofPlanRepository
                        : nil
                )
            }
        }

        func intakeScenarioAnswers(_ scenario: AppLaunchScenario?) -> [IntakeQuestion: String] {
            switch scenario {
            case .intakePopulated:
                [.goals: "Build strength"]
            case .intakeComplete:
                [
                    .goals: "Improve strength",
                    .schedule: "Two flexible days",
                    .equipment: "Home equipment",
                    .constraints: "Keep sessions brief",
                    .currentTraining: "Restarting after a break",
                    .eatingHabits: "Mostly home-cooked meals",
                    .sleep: "Schedule varies",
                    .supplements: "None currently",
                    .recurringObstacles: "Getting started can be hard",
                ]
            case .releaseProof:
                [
                    .goals: "Build strength while maintaining energy",
                    .schedule: "Two flexible training days, with short backup sessions",
                    .equipment: "Dumbbells and one unfamiliar machine",
                    .constraints: "Keep the week adaptable and preserve recovery",
                    .currentTraining: "Returning to consistent full-body sessions",
                    .eatingHabits: "Fitatu logs most meals; one day may arrive late",
                    .sleep: "Usually seven hours, with occasional short nights",
                    .supplements: "No supplements currently",
                    .recurringObstacles: "Work meetings can displace a planned session",
                ]
            case .empty, .intake, .intakeOffline, .intakeError, .populated, .midweekPattern,
                 .lateBedtimeAlert,
                 .shortNightWindDown,
                 .adhdLowEnergy, .offline, .error, .training, .trainingOffline, .trainingError,
                 .calendarPlan, .calendarActivityReview, .calendarOffline, .calendarMovementBreaks,
                 .calendarRoutinePause, .healthEmpty,
                 .healthPopulated,
                 .healthPermissionNotDetermined, .healthPermissionDenied, .healthOffline, .healthError,
                 .healthNutritionIncomplete,
                 .intakeSourcesMissing, .intakeSourcesDenied, .starterWeek, .starterWeekPlan,
                 .calendarStarterWeek, .todayPlannedActivity,
                 .missedSessionRecovery, .planChanged, nil:
                [:]
            }
        }
    }
#endif
