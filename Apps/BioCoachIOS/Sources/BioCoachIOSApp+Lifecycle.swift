import BioCoachPersistence
import SwiftUI

extension BioCoachIOSApp {
    var body: some Scene {
        WindowGroup {
            switch launchScenario {
            case .training, .trainingOffline, .trainingError:
                TrainingView()
            case .calendarPlan, .calendarActivityReview, .calendarOffline, .calendarMovementBreaks,
                 .calendarRoutinePause:
                NavigationStack {
                    CalendarPlanView(
                        persists: false,
                        startsOffline: launchScenario == .calendarOffline,
                        importedActivities: launchScenario == .calendarActivityReview
                            ? [AppLaunchScenario.activityReviewLifting]
                            : [],
                        initialPlans: launchScenario == .calendarActivityReview
                            ? [AppLaunchScenario.activityReviewPlan]
                            : [],
                        routineRepository: launchScenario == .calendarRoutinePause
                            ? WellnessRoutineRepository(file: nil)
                            : nil,
                        calendarSource: calendarSource(for: launchScenario),
                        selectedCalendarIds: launchScenario == .calendarMovementBreaks ? ["work"] :
                            launchScenario == .calendarRoutinePause ? ["personal"] : [],
                        initialTargetCalendarId: launchScenario == .calendarMovementBreaks ? "work" : nil,
                        initialAvailability: launchScenario == .calendarRoutinePause
                            ? DateInterval(
                                start: AppLaunchScenario.routinePauseStartDate,
                                end: AppLaunchScenario.routinePauseStartDate.addingTimeInterval(5 * 86400)
                            )
                            : nil
                    )
                    .environmentObject(CoachingTrialController())
                }
            #if DEBUG
                case .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
                     .intakeSourcesMissing, .intakeSourcesDenied, .releaseProof:
                    intakeScenarioContent(launchScenario)
                        .environmentObject(CoachingTrialController())
            #endif
            default:
                rootContent()
                    .environmentObject(CoachingTrialController())
            }
        }
    }
}
