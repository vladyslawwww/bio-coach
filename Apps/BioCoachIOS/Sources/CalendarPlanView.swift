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
    @StateObject private var planner: CalendarPlanner
    private let workouts: [WorkoutSession]
    private let importedActivities: [ImportedActivity]
    @State private var activityMatches: [ActivityMatch] = []
    private let starterWeek: StarterWeek?
    private let sleep: SleepRecord?
    private let sleepEvidenceDay: Date?
    private let onOpenTraining: () -> Void
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(4 * 3600)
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
        calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil,
        selectedCalendarIds: Set<String> = [],
        initialTargetCalendarId: String? = nil,
        initialAvailability: DateInterval? = nil,
        sleep: SleepRecord? = nil,
        sleepEvidenceDay: Date? = nil,
        onOpenTraining: @escaping () -> Void = {}
    ) {
        self.workouts = workouts
        self.importedActivities = importedActivities
        self.starterWeek = starterWeek
        self.sleep = sleep
        self.sleepEvidenceDay = sleepEvidenceDay
        self.onOpenTraining = onOpenTraining
        _start = State(initialValue: initialAvailability?.start ?? Date())
        _end = State(initialValue: initialAvailability?.end ?? Date().addingTimeInterval(4 * 3600))
        let planner = CalendarPlanner(
            persists: persists,
            startsOffline: startsOffline,
            repository: repository,
            initialPlans: initialPlans,
            starterWeek: starterWeek,
            routineRepository: routineRepository,
            source: calendarSource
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
            if let starterWeek {
                StarterWeekSection(week: starterWeek, showsAllSessions: true, onOpenWorkout: onOpenTraining)
            }
            calendarsSection
            if let proposal = planner.routinePauseProposal {
                Section("Possible calendar disruption") {
                    Text(proposal.reason)
                        .accessibilityIdentifier(AccessibilityID.calendarPauseProposal)
                    LabeledContent(
                        "From",
                        value: proposal.startDate.formatted(date: .abbreviated, time: .omitted)
                    )
                    LabeledContent(
                        "Until",
                        value: proposal.endDate.formatted(date: .abbreviated, time: .omitted)
                    )
                    Text("Your routine stays unchanged unless you confirm this date range.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Pause routine for these dates") {
                        Task {
                            await planner.confirmRoutinePause()
                            NotificationCenter.default.post(
                                name: .bioCoachRecoveryReminderSettingsChanged,
                                object: nil
                            )
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.calendarPauseConfirm)
                    Button("Keep current routine") { Task { await planner.dismissRoutinePauseProposal() } }
                        .accessibilityIdentifier(AccessibilityID.calendarPauseDismiss)
                }
            }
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
            if
                let sleep, sleep.durationHours < SleepWindDownPlanner.defaultSleepGoalHours,
                let sleepEvidenceDay
            {
                Section("Recovery") {
                    Button("Protect next wind-down") {
                        let start = sleepEvidenceDay.addingTimeInterval(sleep.bedtimeHour24 * 3600)
                        let windDown = DateInterval(start: start, duration: 1800)
                        Task { await planner.protectWindDown(sleep: sleep, during: windDown) }
                    }
                    .accessibilityIdentifier(AccessibilityID.protectWindDown)
                    Text("One short night is a cue to protect sleep. Your prescribed workout stays planned.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !planner.changes.isEmpty {
                Section("Latest plan change") {
                    ActivityPlanChangeSummary(
                        changes: planner.changes,
                        canUndoLatest: planner.canUndoLatestChange
                    ) { change in
                        Task { await planner.undoRecovery(change) }
                    }
                }
            }
            PlanAdherenceSection(plans: planner.plans, workouts: workouts, matches: activityMatches)
            CoachingTrialReviewSection()
        }
        .onChange(of: planner.targetCalendarId) { _, calendarId in
            guard let calendarId, let starterWeek else { return }
            Task { await planner.reserveStarterWeek(starterWeek, in: calendarId) }
        }
        .onChange(of: planner.selected) { _, selected in
            guard !selected.isEmpty else { return }
            Task {
                do {
                    try await planner.proposeRoutinePauseIfNeeded(in: DateInterval(start: start, end: end))
                } catch {
                    await MainActor.run {
                        planner.message = "Could not check the selected dates for routine disruption."
                    }
                }
            }
        }
        .confirmationDialog(
            "Did you delete this workout from Calendar?",
            isPresented: Binding(
                get: { planner.pendingDeletionConfirmation != nil },
                set: { isPresented in
                    if !isPresented {
                        planner.keepUnresolvedCalendarPlan()
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            if let plan = planner.pendingDeletionConfirmation {
                Button("Record skip", role: .destructive) {
                    Task { await planner.confirmExternalDeletion(plan) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarDeletionConfirm)
            }
            Button("Keep plan and recheck later", role: .cancel) {
                planner.keepUnresolvedCalendarPlan()
            }
            .accessibilityIdentifier(AccessibilityID.calendarDeletionKeep)
        } message: {
            Text("Bio-Coach could not find the workout. Confirm only if you deleted it.")
        }
        .navigationTitle("Plan activity")
        .task {
            await planner.load()
            do {
                try await planner.proposeRoutinePauseIfNeeded(in: DateInterval(start: start, end: end))
            } catch {
                planner.message = "Could not check the selected dates for routine disruption."
            }
            activityMatches = await planner.loadActivityMatches()
            resolveActivityMatches()
        }
        .onChange(of: planner.plans) { resolveActivityMatches() }
        .onChange(of: importedActivities) { resolveActivityMatches() }
        .onChange(of: activityMatches) { _, matches in Task { await planner.saveMatches(matches) } }
    }

    private var calendarsSection: some View {
        Section("Calendars") {
            Button("Connect calendars") {
                Task { await planner.connect(availability: DateInterval(start: start, end: end)) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarConnect)
            ForEach(planner.calendars) { calendar in
                Toggle(calendar.title, isOn: selectionBinding(for: calendar.id))
            }
            if !planner.writableCalendars.isEmpty {
                Picker("Target calendar for Bio-Coach events", selection: $planner.targetCalendarId) {
                    Text("Local only (no export)").tag(String?.none)
                    ForEach(planner.writableCalendars) { calendar in
                        Text(calendar.title).tag(Optional(calendar.id))
                    }
                }
                .accessibilityIdentifier(AccessibilityID.calendarTarget)
            }
            if planner.canUndoStarterWeek, let starterWeek {
                Button("Undo starter-week calendar reservations", role: .destructive) {
                    Task { await planner.undoStarterWeek(starterWeek) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarUndoStarterWeek)
            }
            if planner.canRetryStarterWeek, let starterWeek, let calendarId = planner.targetCalendarId {
                Button("Retry starter-week reservations") {
                    Task { await planner.reserveStarterWeek(starterWeek, in: calendarId) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarRetryStarterWeek)
            }
            Text(planner.message)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.calendarStatus)
        }
    }

    private func selectionBinding(for calendarId: String) -> Binding<Bool> {
        Binding(
            get: { planner.selected.contains(calendarId) },
            set: { isSelected in
                if isSelected {
                    planner.selected.insert(calendarId)
                } else {
                    planner.selected.remove(calendarId)
                }
                planner.clearSuggestion()
            }
        )
    }
}

private extension CalendarPlanView {
    func resolveActivityMatches() {
        let manualConfirmations = activityMatches.filter { $0.source == .manualEntry }
        let importedMatches = PlannedActivityMatcher().resolve(
            plans: planner.plans,
            activities: importedActivities,
            existingMatches: activityMatches.filter { match in
                if case .matched = match.outcome {
                    return true
                }
                return false
            }
        )
        activityMatches = importedMatches + manualConfirmations.filter { confirmation in
            planner.plans.contains(where: { $0.id == confirmation.activityID })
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
