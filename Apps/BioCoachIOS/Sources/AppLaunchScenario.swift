import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

/// Deterministic launch scenarios enabling UAT reviewer agents to jump into any UI state via
/// `--biocoach-scenario <id>` in DEBUG builds without affecting production launches.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case empty
    case intake
    case intakePopulated
    case intakeOffline
    case intakeError
    case intakeComplete
    case intakeSourcesMissing
    case intakeSourcesDenied
    case starterWeek
    case starterWeekPlan
    case calendarStarterWeek
    case todayPlannedActivity
    case populated
    case midweekPattern
    case lateBedtimeAlert
    case shortNightWindDown
    case adhdLowEnergy
    case offline
    case error
    case training
    case trainingOffline
    case trainingError
    case calendarPlan
    case calendarActivityReview
    case calendarOffline
    case calendarMovementBreaks
    case calendarRoutinePause
    case missedSessionRecovery
    case planChanged
    case healthEmpty
    case healthPopulated
    case healthPermissionNotDetermined
    case healthPermissionDenied
    case healthOffline
    case healthError
    case healthNutritionIncomplete
    #if DEBUG
        case releaseProof
    #endif

    static let fixtureDate = Date(timeIntervalSince1970: 1_760_000_000)

    static let activityReviewPlan = PlannedActivityBlock(
        id: UUID(uuid: (32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
        activityKind: .gym,
        startDate: fixtureDayStart.addingTimeInterval(12 * 3600),
        endDate: fixtureDayStart.addingTimeInterval(13 * 3600)
    )

    static let activityReviewLifting = ImportedActivity(
        id: UUID(uuid: (32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
        activityKind: .gym,
        startedAt: fixtureDayStart.addingTimeInterval(12 * 3600 + 300),
        durationMinutes: 60,
        source: .appleHealth,
        hasSetDetail: false
    )

    static var fixtureCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    static var fixtureDayStart: Date {
        fixtureCalendar.startOfDay(for: fixtureDate)
    }

    static var fixtureDayId: String {
        DailyHealthSnapshot.dayIdentifier(for: fixtureDayStart, calendar: fixtureCalendar)
    }

    /// Returns a launch scenario ONLY when `--biocoach-scenario <id>` is explicitly passed in DEBUG builds.
    /// Production launches always return `nil` so real HealthKit and SwiftData adapters are used.
    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self? {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--biocoach-scenario"),
                arguments.indices.contains(flagIdx + 1),
                let parsed = Self(rawValue: arguments[flagIdx + 1])
            else {
                return nil
            }
            return parsed
        #else
            return nil
        #endif
    }

    var isReleaseProof: Bool {
        #if DEBUG
            self == .releaseProof
        #else
            false
        #endif
    }

    var releaseProofAvailability: DateInterval? {
        #if DEBUG
            isReleaseProof ? Self.releaseProofRecoveryWindow : nil
        #else
            nil
        #endif
    }

    var releaseProofReferenceDate: Date? {
        #if DEBUG
            isReleaseProof ? Self.fixtureDate : nil
        #else
            nil
        #endif
    }

    // Imported HealthKit records staged on the DEBUG fake data source for this scenario.
}

extension AppLaunchScenario {
    var initialAuthStatus: HealthAuthorizationStatus {
        switch self {
        case .healthPermissionNotDetermined:
            .notDetermined
        case .healthPermissionDenied, .intakeSourcesDenied:
            .sharingDenied
        default:
            .requestCompleted
        }
    }

    #if DEBUG
        static var releaseProofWeekStart: Date {
            fixtureCalendar.dateInterval(of: .weekOfYear, for: fixtureDate)?.start ?? fixtureDayStart
        }

        static var releaseProofMissedPlan: PlannedActivityBlock {
            let start = releaseProofWeekStart.addingTimeInterval(24 * 3600 + 8 * 3600)
            let id: uuid_t = (77, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
            return PlannedActivityBlock(
                id: UUID(uuid: id),
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600),
                createdAt: releaseProofWeekStart
            )
        }

        static var releaseProofConflictedPlan: PlannedActivityBlock {
            let start = fixtureDate.addingTimeInterval(4 * 3600)
            let id: uuid_t = (77, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)
            return PlannedActivityBlock(
                id: UUID(uuid: id),
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600),
                calendarEventId: "release-proof-gym",
                targetCalendarId: "release-proof-work",
                createdAt: releaseProofWeekStart
            )
        }

        static var releaseProofConflictWindow: CalendarBusyWindow {
            let plan = releaseProofConflictedPlan
            return CalendarBusyWindow(
                id: "release-proof-meeting",
                calendarId: "release-proof-work",
                title: "Synthetic meeting",
                startDate: plan.startDate.addingTimeInterval(15 * 60),
                endDate: plan.startDate.addingTimeInterval(45 * 60)
            )
        }

        static var releaseProofRecoveryWindow: DateInterval {
            DateInterval(
                start: fixtureDate.addingTimeInterval(2 * 3600),
                end: fixtureDate.addingTimeInterval(8 * 3600)
            )
        }

        static var releaseProofCalendarSource: InMemoryCalendarDataSource {
            InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "release-proof-work", title: "Synthetic work")],
                busyWindows: [releaseProofConflictWindow],
                ownedPlans: [releaseProofConflictedPlan]
            )
        }
    #endif
}
