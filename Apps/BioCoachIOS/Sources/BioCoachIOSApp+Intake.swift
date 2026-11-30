import BioCoachDomain
import BioCoachPersistence
import SwiftUI

#if DEBUG
    extension BioCoachIOSApp {
        @ViewBuilder
        func intakeScenarioContent(_ scenario: AppLaunchScenario?) -> some View {
            let answers = intakeScenarioAnswers(scenario)
            IntakeGateView(
                profileID: "synthetic-intake-profile",
                store: IntakeDraftStore(file: nil),
                healthStore: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied
                    ? HealthStore.makeForScenario(scenario ?? .intake)
                    : nil,
                requiresSourceSetup: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied,
                starterWeekRepository: InMemoryStarterWeekRepository(),
                initialAnswers: answers,
                isOffline: scenario == .intakeOffline,
                startsWithLoadError: scenario == .intakeError
            ) { starterWeek in
                ContentView(
                    initialScenario: .empty,
                    health: HealthStore.makeForScenario(.empty),
                    loadsDeviceWorkouts: false,
                    starterWeek: starterWeek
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
