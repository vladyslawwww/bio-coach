import BioCoachAnalytics
import BioCoachDomain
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

    func stack(executor: BioCoachAppToolExecutor) -> some View {
        NavigationStack(path: $path) {
            SpindleHomeView(
                day: SpindleDay.build(
                    input: analyticsInput,
                    routine: routineEvaluation,
                    thresholds: dailyRoutine.archive.config.pillarThresholds
                ),
                routine: routineEvaluation,
                date: health.now(),
                banner: notice ?? health.bannerMessage,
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
    private func destination(_ route: SpindleRoute, executor: BioCoachAppToolExecutor) -> some View {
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
