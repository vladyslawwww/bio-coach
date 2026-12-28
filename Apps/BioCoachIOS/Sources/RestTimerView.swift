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
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(timer: RestTimer?, start: @escaping () -> Void, skip: @escaping () -> Void) {
        self.timer = timer
        self.start = start
        self.skip = skip
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer?.remaining(at: context.date) ?? 0
            let total = max(timer?.duration ?? 90, 1)
            let progress = min(max(remaining / total, 0), 1)
            VStack(spacing: BioSpacing.sm) {
                Text("Rest timer")
                    .font(.headline)
                ZStack {
                    Circle()
                        .stroke(
                            BioColor.slateMist.opacity(0.22),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            BioColor.readiness,
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(
                            BioMotion.calm(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
                            value: progress
                        )
                    Text(
                        Duration.seconds(remaining.rounded(.up))
                            .formatted(.time(pattern: .minuteSecond))
                    )
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .monospacedDigit()
                }
                .padding(6)
                .frame(width: 136, height: 136)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(AccessibilityID.restRemaining)
                HStack(spacing: BioSpacing.sm) {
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
            .frame(maxWidth: .infinity)
            .padding(.vertical, BioSpacing.xs)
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
