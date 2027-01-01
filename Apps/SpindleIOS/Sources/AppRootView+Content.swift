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
            ask: { askCoach($0) },
            openSetup: { showsCoachSetup = true }
        )
    }

    var currentPause: RoutinePause? {
        wellness.snapshot.pause(on: health.now(), calendar: health.calendar)
    }

    private var pauseBanner: String? {
        currentPause.map {
            "Routine paused until \($0.lastDay.formatted(.dateTime.day().month(.wide))). "
                + "Tell Coach to resume it."
        }
    }

    func openTraining() {
        fitNotes.jumpToToday()
        if path.last != .training {
            path.append(.training)
        }
    }

    func askCoach(_ prompt: String) {
        coachStore.pendingPromptDraft = prompt
        sheet = nil
        if path.last != .coach {
            path.append(.coach)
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
                calendar: health.calendar,
                navigator: navigator
            )
        case .training:
            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                preferredMVSMinutes: dailyRoutine.archive.config.preferredMVSMinutes,
                navigator: navigator,
                onWorkoutSaved: workoutSaved
            )
        case .coach:
            CoachChatView(
                store: coachStore,
                voice: voice,
                executor: executor,
                drafts: chatDrafts,
                onOpenSetup: { showsCoachSetup = true }
            )
        case .numbers:
            SpindleNumbersView(
                health: health, wellness: wellness, motivation: dailyMotivation, navigator: navigator
            )
        case .pastDays:
            SpindlePastDaysView(input: analyticsInput, thresholds: thresholds)
        case .everything:
            SpindleEverythingView(navigator: navigator)
        }
    }

    private func workoutSaved() {
        publishWidgetSnapshot()
        if scenario == nil {
            Task { await CoachProactiveNotifications.evaluate(health: health) }
        }
    }
}
