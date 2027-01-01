import SpindleDomain
import SwiftUI
import UserNotifications
import WatchKit

/// The rest between sets. A notification taps the wrist when the app is no longer open.
@MainActor
@Observable
final class WatchRest {
    private static let notificationID = "spindle.watch.rest"
    /// Later than this after the end, the app was asleep and the notification has done the tapping.
    private static let onTime: TimeInterval = 2
    private(set) var timer: RestTimer?
    private var end: Task<Void, Never>?
    private var notice: Task<Void, Never>?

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

    /// The end is awaited here and not in a view, so it also arrives on another page. Notifications are
    /// set in order, so a quick second tap never loses to the first.
    private func set(_ timer: RestTimer?) {
        self.timer = timer
        end?.cancel()
        end = timer.map { timer in Task { await finish(timer) } }
        let previous = notice
        notice = Task {
            await previous?.value
            await Self.notify(at: timer?.deadline)
        }
    }

    private func finish(_ timer: RestTimer) async {
        do {
            try await Task.sleep(for: .seconds(timer.remaining(at: .now)))
        } catch { return }
        // It may end just before a newer rest replaces it.
        guard !Task.isCancelled else { return }
        let isOpen = WKApplication.shared().applicationState == .active
        if isOpen, Date.now.timeIntervalSince(timer.deadline) < Self.onTime {
            WKInterfaceDevice.current().play(.notification)
        }
        self.timer = nil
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
                .accessibilityLabel { time in
                    Text("Rest left")
                    time
                }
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
    }
}
