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
    let timer: RestTimer?
    let start: () -> Void
    let skip: () -> Void
    @State private var activityTask: Task<Void, Never>?

    init(timer: RestTimer?, start: @escaping () -> Void, skip: @escaping () -> Void) {
        self.timer = timer
        self.start = start
        self.skip = skip
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer?.remaining(at: context.date) ?? 0
            VStack(spacing: 12) {
                Text("Rest timer").font(.headline)
                ZStack {
                    Gauge(value: Double(remaining), in: 0 ... 90) {
                        Text("Rest")
                    } currentValueLabel: {
                        Text(
                            Duration.seconds(remaining.rounded(.up))
                                .formatted(.time(pattern: .minuteSecond))
                        )
                    }
                    .gaugeStyle(.accessoryCircular)
                    .tint(BioColor.readiness)
                }
                .frame(width: 140, height: 140)
                .accessibilityIdentifier(AccessibilityID.restRemaining)
                HStack {
                    if timer == nil {
                        Button("Start", action: start)
                            .accessibilityIdentifier(AccessibilityID.restStart)
                    } else {
                        Button("Skip", action: skip)
                            .accessibilityIdentifier(AccessibilityID.restSkip)
                        Button("Restart", action: start)
                            .accessibilityIdentifier(AccessibilityID.restRestart)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .onChange(of: timer?.deadline, initial: true) { _, deadline in
            updateActivity(deadline: deadline)
        }
    }

    private func updateActivity(deadline: Date?) {
        let previous = activityTask
        activityTask = Task {
            await previous?.value
            for activity in Activity<RestActivity>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            guard let deadline, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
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
}
