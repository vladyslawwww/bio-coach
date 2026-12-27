import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension AccessibilityID {
    static let calendarTitle = "biocoach.calendar.title"
    static let calendarConnect = "biocoach.calendar.connect"
    static let calendarFind = "biocoach.calendar.find"
    static let calendarSave = "biocoach.calendar.save"
    static let calendarDelete = "biocoach.calendar.delete"
    static let calendarUndo = "biocoach.calendar.undo"
    static let calendarUndoStarterWeek = "biocoach.calendar.undoStarterWeek"
    static let calendarRetryStarterWeek = "biocoach.calendar.retryStarterWeek"
    static let calendarTarget = "biocoach.calendar.target"
    static let calendarStatus = "biocoach.calendar.status"
    static let calendarSuggestion = "biocoach.calendar.suggestion"
    static let calendarActivity = "biocoach.calendar.activity"
    static let calendarPauseProposal = "biocoach.calendar.pauseProposal"
    static let calendarPauseConfirm = "biocoach.calendar.pauseConfirm"
    static let calendarPauseDismiss = "biocoach.calendar.pauseDismiss"
    static let calendarStart = "biocoach.calendar.start"
    static let calendarEnd = "biocoach.calendar.end"
    static let calendarScheduleMovement = "biocoach.calendar.scheduleMovement"
    static let calendarPlannedWalk = "biocoach.calendar.planned.walk"
    static let calendarPlannedStandingBreak = "biocoach.calendar.planned.standingBreak"
    static let calendarRecovery = "biocoach.calendar.recovery"
    static let calendarRecoveryShorter = "biocoach.calendar.recovery.shorter"
    static let calendarRecoveryLater = "biocoach.calendar.recovery.later"
    static let calendarRecoveryRest = "biocoach.calendar.recovery.rest"
    static let calendarSkipped = "biocoach.calendar.skipped"
    static let calendarDeletionConfirm = "biocoach.calendar.deletion.confirm"
    static let calendarDeletionKeep = "biocoach.calendar.deletion.keep"
    static let calendarOverlap = "biocoach.calendar.overlap"
    static let calendarOverlapAlternative = "biocoach.calendar.overlap.alternative"
    static let planChangeReason = "biocoach.planChange.reason"
    static let planChangeUndo = "biocoach.planChange.undo"
    static let planChangeEarlier = "biocoach.planChange.earlier"
    static let protectWindDown = "biocoach.calendar.protectWindDown"
}

struct CalendarPlanView: View {
    @StateObject var planner: CalendarPlanner
    private let workouts: [WorkoutSession]
    let importedActivities: [ImportedActivity]
    @State var activityMatches: [ActivityMatch] = []
    private let starterWeek: StarterWeek?
    private let sleep: SleepRecord?
    private let sleepEvidenceDay: Date?
    private let onOpenTraining: () -> Void
    private let onPlanChanges: () -> Void
    @State var start = Date()
    @State var end = Date().addingTimeInterval(4 * 3600)
    @State private var activity: PlannedActivityKind = .gym

    init(
        persists: Bool = true,
        startsOffline: Bool = false,
        workouts: [WorkoutSession] = [],
        importedActivities: [ImportedActivity] = [],
        starterWeek: StarterWeek? = nil,
        repository: (any ActivityPlanStoring)? = nil,
        initialPlans: [PlannedActivityBlock] = [],
        routineRepository: (any WellnessRoutineRepositoryProtocol)? = nil,
        preferenceRepository: CoachPreferenceRepository = .local,
        calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil,
        selectedCalendarIds: Set<String> = [],
        initialTargetCalendarId: String? = nil,
        initialAvailability: DateInterval? = nil,
        now: @escaping @Sendable () -> Date = Date.init,
        sleep: SleepRecord? = nil,
        sleepEvidenceDay: Date? = nil,
        onOpenTraining: @escaping () -> Void = {},
        onPlanChanges: @escaping () -> Void = {}
    ) {
        self.workouts = workouts
        self.importedActivities = importedActivities
        self.starterWeek = starterWeek
        self.sleep = sleep
        self.sleepEvidenceDay = sleepEvidenceDay
        self.onOpenTraining = onOpenTraining
        self.onPlanChanges = onPlanChanges
        _start = State(initialValue: initialAvailability?.start ?? Date())
        _end = State(initialValue: initialAvailability?.end ?? Date().addingTimeInterval(4 * 3600))
        let planner = CalendarPlanner(
            persists: persists,
            startsOffline: startsOffline,
            repository: repository,
            initialPlans: initialPlans,
            starterWeek: starterWeek,
            routineRepository: routineRepository,
            preferenceRepository: preferenceRepository,
            source: calendarSource,
            now: now
        )
        planner.selected = selectedCalendarIds
        planner.targetCalendarId = initialTargetCalendarId
        _planner = StateObject(wrappedValue: planner)
    }

    var body: some View {
        Form {
            Text("Activity Planner")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.calendarTitle)
            Section("This week") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BioSpacing.sm) {
                        ForEach(0 ..< 7, id: \.self) { offset in
                            let date = Calendar.current.date(
                                byAdding: .day,
                                value: offset,
                                to: Calendar.current.startOfDay(for: start)
                            ) ?? start
                            VStack(spacing: 4) {
                                Text(date.formatted(.dateTime.weekday(.narrow)))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(date.formatted(.dateTime.day()))
                                    .font(.headline)
                            }
                            .frame(width: 44, height: 58)
                            .bioCardChrome(
                                radius: BioRadius.chip,
                                tint: Calendar.current.isDate(date, inSameDayAs: start)
                                    ? BioColor.strength
                                    : nil,
                                sunken: !Calendar.current.isDate(date, inSameDayAs: start)
                            )
                        }
                    }
                }
            }
            StarterWeekDisplay(week: starterWeek, onOpenWorkout: onOpenTraining)
            CalendarCalendarAccessSection(
                planner: planner,
                start: start,
                end: end,
                starterWeek: starterWeek
            )
            CalendarRoutinePauseProposalSection(
                proposal: planner.routinePauseProposal,
                onConfirm: {
                    Task {
                        await planner.confirmRoutinePause()
                        NotificationCenter.default.post(
                            name: .bioCoachRecoveryReminderSettingsChanged,
                            object: nil
                        )
                    }
                },
                onDismiss: { Task { await planner.dismissRoutinePauseProposal() } }
            )
            CalendarWindowPlanningSection(
                planner: planner,
                start: $start,
                end: $end,
                activity: $activity
            )
            CustomCommitmentSection(
                planner: planner,
                availability: DateInterval(start: start, end: end)
            )
            ConditioningGoalSection(planner: planner, start: start, end: end)
            CalendarPlanListSection(
                planner: planner,
                availability: DateInterval(start: start, end: end),
                workouts: workouts,
                matches: $activityMatches
            )
            ImportedActivityMatchSection(
                plans: planner.plans,
                activities: importedActivities,
                matches: $activityMatches
            )
            CalendarWindDownSection(sleep: sleep, evidenceDay: sleepEvidenceDay, planner: planner)
            CalendarLatestChangeSection(
                changes: planner.changes,
                canUndoLatest: planner.canUndoLatestChange,
                onUndo: { change in Task { await planner.undoRecovery(change) } }
            )
            PlanAdherenceSection(plans: planner.plans, workouts: workouts, matches: activityMatches)
            CoachingTrialReviewSection()
        }
        .onChange(of: planner.targetCalendarId) { _, calendarId in
            guard let calendarId, let starterWeek else { return }
            Task { await planner.reserveStarterWeek(starterWeek, in: calendarId) }
        }
        .onChange(of: planner.selected) { _, selected in
            guard !selected.isEmpty else { return }
            Task { await checkRoutinePauseForSelectedDates() }
        }
        .calendarDeletionConfirmation(planner: planner)
        .navigationTitle("Plan activity")
        .task {
            await loadCalendarPlanner()
        }
        .onChange(of: planner.plans) {
            resolveActivityMatches()
            onPlanChanges()
        }
        .onChange(of: planner.changes) { onPlanChanges() }
        .onChange(of: importedActivities) { resolveActivityMatches() }
        .onChange(of: activityMatches) { _, matches in
            Task {
                await planner.saveMatches(matches)
                onPlanChanges()
            }
        }
    }
}

private extension PlannedActivityKind {
    var displayLabel: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        case .custom: "Custom commitment"
        }
    }
}
