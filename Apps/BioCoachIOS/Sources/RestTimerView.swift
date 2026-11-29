import ActivityKit
import BioCoachDomain
import SwiftUI

extension AccessibilityID {
    static let restRemaining = "biocoach.training.restRemaining"
    static let restStart = "biocoach.training.restStart"
    static let restSkip = "biocoach.training.restSkip"
    static let restRestart = "biocoach.training.restRestart"
}

struct RestTimerView: View {
    let duration: TimeInterval
    @State private var timer: RestTimer?
    @State private var activityTask: Task<Void, Never>?

    init(duration: TimeInterval = 90) {
        self.duration = duration
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer?.remaining(at: context.date) ?? 0
            VStack(spacing: 12) {
                Text("Rest timer").font(.headline)
                Text(Duration.seconds(remaining.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
                    .font(.title.monospacedDigit())
                    .accessibilityIdentifier(AccessibilityID.restRemaining)
                HStack {
                    if timer == nil {
                        Button("Start") { start() }
                            .accessibilityIdentifier(AccessibilityID.restStart)
                    } else {
                        Button("Skip") { skip() }
                            .accessibilityIdentifier(AccessibilityID.restSkip)
                        Button("Restart") { start() }
                            .accessibilityIdentifier(AccessibilityID.restRestart)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func start() {
        let next = RestTimer.started(duration: duration, at: .now)
        timer = next
        let previous = activityTask
        activityTask = Task {
            await previous?.value
            for activity in Activity<RestActivity>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            guard
                ActivityAuthorizationInfo().areActivitiesEnabled,
                let deadline = next.deadline else { return }
            do {
                _ = try Activity.request(
                    attributes: RestActivity(),
                    content: ActivityContent(
                        state: RestActivity.ContentState(deadline: deadline),
                        staleDate: deadline
                    )
                )
            } catch {
                // The in-app timer remains available if the system declines the activity.
            }
        }
    }

    private func skip() {
        timer = nil
        let previous = activityTask
        activityTask = Task {
            await previous?.value
            for activity in Activity<RestActivity>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
