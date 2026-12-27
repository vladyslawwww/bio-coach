import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

private struct WatchWorkoutSink: WatchSessionSinkProtocol {
    let repository: any WorkoutSessionRepositoryProtocol

    func containsSession(id: UUID) async throws -> Bool {
        try await repository.fetch(id: id) != nil
    }

    func saveSession(_ session: WorkoutSession) async throws {
        try await repository.upsert(session)
        NotificationCenter.default.post(name: .bioCoachWatchWorkoutSaved, object: nil)
    }
}

func calendarSource(
    for scenario: AppLaunchScenario?
) -> (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? {
    switch scenario {
    case .calendarMovementBreaks:
        InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")]
        )
    case .calendarRoutinePause:
        InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "personal", title: "Personal")],
            busyWindows: [AppLaunchScenario.routinePauseCalendarWindow]
        )
    default:
        nil
    }
}

enum AppLaunchRepositories {
    static let todayPlanRepository: ActivityPlanRepository = {
        let dayStart = AppLaunchScenario.fixtureDayStart
        let walkID: uuid_t = (54, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        let standingID: uuid_t = (55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        return ActivityPlanRepository(file: nil, initialPlans: [
            PlannedActivityBlock(
                id: UUID(uuid: walkID),
                activityKind: .walk,
                startDate: dayStart.addingTimeInterval(10 * 3600),
                endDate: dayStart.addingTimeInterval(10 * 3600 + 900),
                createdAt: dayStart
            ),
            PlannedActivityBlock(
                id: UUID(uuid: standingID),
                activityKind: .standingBreak,
                startDate: dayStart.addingTimeInterval(14 * 3600),
                endDate: dayStart.addingTimeInterval(14 * 3600 + 300),
                createdAt: dayStart
            ),
        ])
    }()
}

@main
struct BioCoachIOSApp: App {
    static let missedSessionRecoveryRepository = ActivityPlanRepository(file: nil)

    static let planChangeSummaryRepository: ActivityPlanRepository = {
        let day = AppLaunchScenario.fixtureDayStart
        let idBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)
        let firstChangeBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3)
        let secondChangeBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4)
        let id = UUID(uuid: idBytes)
        let before = PlannedActivityBlock(
            id: id,
            activityKind: .gym,
            startDate: day,
            endDate: day + 3600,
            createdAt: day
        )
        let firstAfter = before.rescheduled(by: 86400)
        let latest = before.rescheduled(by: 172_800)
        return ActivityPlanRepository(
            file: nil,
            initialPlans: [latest],
            initialChanges: [
                ActivityPlanChange(
                    id: UUID(uuid: firstChangeBytes),
                    planID: id,
                    before: before,
                    after: firstAfter,
                    reason: "The first time did not fit your selected availability.",
                    changedAt: day + 86400
                ),
                ActivityPlanChange(
                    id: UUID(uuid: secondChangeBytes),
                    planID: id,
                    before: firstAfter,
                    after: latest,
                    reason: "A later opening fit the saved session.",
                    changedAt: day + 172_800
                ),
            ]
        )
    }()

    #if DEBUG
        static let releaseProofPlanRepository = ActivityPlanRepository(
            file: nil,
            initialPlans: [
                AppLaunchScenario.releaseProofMissedPlan,
                AppLaunchScenario.releaseProofConflictedPlan,
            ]
        )
    #endif

    let launchScenario = AppLaunchScenario.current()
    let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(
            sink: WatchWorkoutSink(repository: TrainingSessionStore.localRepository)
        )
    )

    init() {
        #if DEBUG
            if launchScenario?.isReleaseProof != true {
                RecoveryReminderNotificationController.shared.install()
            }
        #else
            RecoveryReminderNotificationController.shared.install()
        #endif
    }
}
