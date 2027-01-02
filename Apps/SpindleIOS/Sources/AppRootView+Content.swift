import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AppRootView {
    var navigator: SpindleNavigator {
        SpindleNavigator(
            open: { route in
                if route == .training {
                    openTraining()
                } else if path.last != route {
                    path.append(route)
                }
            },
            present: { sheet = $0 },
            ask: { askClew($0) },
            openSetup: { showsClewSetup = true }
        )
    }

    var currentPause: RoutinePause? {
        wellness.snapshot.pause(on: health.now(), calendar: health.calendar)
    }

    private var pauseBanner: String? {
        currentPause.map {
            "Routine paused until \($0.lastDay.formatted(.dateTime.day().month(.wide))). "
                + "Tell Clew to resume it."
        }
    }

    func openTraining() {
        fitNotes.jumpToToday()
        if path.last != .training {
            path.append(.training)
        }
    }

    func askClew(_ prompt: String) {
        clewStore.pendingPromptDraft = prompt
        sheet = nil
        if path.last != .clew {
            path.append(.clew)
        }
    }

    func stack(executor: SpindleAppToolExecutor) -> some View {
        NavigationStack(path: $path) {
            SpindleHomeView(
                day: SpindleDay.build(
                    input: analyticsInput,
                    routine: routineEvaluation,
                    thresholds: dailyRoutine.archive.config.pillarThresholds
                ),
                routine: routineEvaluation,
                date: health.now(),
                banner: notice ?? health.bannerMessage ?? pauseBanner,
                retry: notice == nil && health.isShowingRetryBanner
                    ? { Task { await health.retrySync() } } : nil,
                toDo: toDoActions,
                navigator: navigator,
                suggestions: suggestions,
                isInFront: path.isEmpty && sheet == nil && !showsClewSetup,
                showsList: $showsList
            )
            .navigationDestination(for: SpindleRoute.self) { route in
                destination(route, executor: executor)
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: SpindleRoute, executor: SpindleAppToolExecutor) -> some View {
        let thresholds = dailyRoutine.archive.config.pillarThresholds
        switch route {
        case let .strand(pillar):
            SpindleStrandView(
                strand: .build(pillar, input: analyticsInput, thresholds: thresholds),
                band: SpindleDay.build(
                    input: analyticsInput, routine: routineEvaluation, thresholds: thresholds
                ).bands.first { $0.pillar == pillar },
                goal: thresholds,
                calendar: health.calendar,
                navigator: navigator
            )
        case .goals:
            GoalsView(goals: goals, health: health, input: analyticsInput) { sheet = .body }
        case .suggestions: SuggestionsView(store: suggestions)
        case .milestones: milestonesDestination
        case .recaps: recapsDestination
        case .training:
            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                voice: voice,
                preferredMVSMinutes: dailyRoutine.archive.config.preferredMVSMinutes,
                navigator: navigator,
                onWorkoutSaved: workoutSaved
            )
        case .clew:
            ClewChatView(
                store: clewStore,
                voice: voice,
                executor: executor,
                drafts: chatDrafts,
                onOpenSetup: { showsClewSetup = true }
            )
        case .numbers:
            SpindleNumbersView(
                health: health, wellness: wellness, numbers: dailyNumbers, navigator: navigator
            )
        case .pastDays:
            SpindlePastDaysView(input: analyticsInput, thresholds: thresholds)
        case .everything:
            SpindleEverythingView(navigator: navigator)
        }
    }

    private var milestonesDestination: some View {
        MilestonesView(
            milestones: ProgressMilestones(input: analyticsInput, bodyGoal: goals.result),
            now: health.now(),
            calendar: health.calendar,
            isInFront: path.last == .milestones && sheet == nil && !showsClewSetup,
            onAskClew: { askClew($0) }
        )
    }

    private var recapsDestination: some View {
        RecapsScreen(
            source: RecapSource(
                input: analyticsInput,
                thresholds: dailyRoutine.archive.config.pillarThresholds,
                bodyGoal: goals.result,
                hiddenPatterns: Set(HiddenPatterns.ids)
            ),
            isInFront: path.last == .recaps && sheet == nil && !showsClewSetup,
            onAskClew: { askClew($0) }
        )
    }

    private func workoutSaved() {
        publishGlance()
        if scenario == nil {
            Task { await ClewProactiveNotifications.evaluate(health: health) }
        }
    }
}
