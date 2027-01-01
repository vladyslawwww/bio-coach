import SpindleDomain
import SwiftUI
import UserNotifications
import WatchKit

/// The rest between sets. A notification taps the wrist when the app is no longer open.
@MainActor
@Observable
final class WatchRest {
    private static let notificationID = "spindle.watch.rest"
    private(set) var timer: RestTimer?

    func start(seconds: Int, at now: Date = .now) {
        set(.started(duration: TimeInterval(seconds), at: now))
    }

    func addTime(at now: Date = .now) {
        guard let timer else { return }
        set(.started(duration: timer.remaining(at: now) + 15, at: now))
    }

    func skip() {
        set(nil)
    }

    /// Waits for the end while the app is open, then taps the wrist.
    func waitForEnd() async {
        guard let timer, timer.remaining(at: .now) > 0 else { return }
        do {
            try await Task.sleep(for: .seconds(timer.remaining(at: .now)))
        } catch { return }
        WKInterfaceDevice.current().play(.notification)
        skip()
    }

    private func set(_ timer: RestTimer?) {
        self.timer = timer
        Task { await Self.notify(at: timer?.deadline) }
    }

    private static func notify(at deadline: Date?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        guard let deadline else { return }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
            let left = deadline.timeIntervalSinceNow
            guard left > 1 else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Ready for the next set."
            content.sound = .default
            try await center.add(UNNotificationRequest(
                identifier: notificationID,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)
            ))
        } catch { return }
    }
}

struct WatchRestView: View {
    let rest: WatchRest
    let timer: RestTimer

    var body: some View {
        VStack(spacing: 6) {
            Text(timerInterval: timer.deadline.addingTimeInterval(-timer.duration) ... timer.deadline)
                .font(SpindleType.display(.largeTitle))
                .monospacedDigit()
                .accessibilityLabel("Rest left")
            ProgressView(
                timerInterval: timer.deadline.addingTimeInterval(-timer.duration) ... timer.deadline,
                label: { EmptyView() },
                currentValueLabel: { EmptyView() }
            )
            .tint(SpindleColor.strength)
            .accessibilityHidden(true)
            HStack {
                Button("15 s more") { rest.addTime() }.accessibilityIdentifier("spindle.watch.restMore")
                Button("Skip") { rest.skip() }.accessibilityIdentifier("spindle.watch.restSkip")
            }
            .font(.footnote.weight(.semibold))
        }
        .task(id: timer) { await rest.waitForEnd() }
    }
}
