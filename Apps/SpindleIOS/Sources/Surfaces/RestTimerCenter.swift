import ActivityKit
import Foundation
import SpindleDomain
import UserNotifications

/// The one rest timer. The training screen, Dynamic Island, Lock Screen and notification all show it.
@MainActor
@Observable
final class RestTimerCenter {
    static let shared = RestTimerCenter()
    private static let notificationID = "spindle.rest"
    /// "Ready" older than this goes away when the app is opened. Until then it can be closed in place.
    private static let linger: TimeInterval = 600

    private(set) var timer: RestTimer?
    private var exercise = ""
    private var next = ""
    private var pending: Task<Void, Never>?

    private init() {
        // The app may be launched in the background only to answer a tap on the running countdown.
        guard let state = Activity<RestActivity>.activities.first?.content.state else { return }
        timer = .started(duration: state.deadline.timeIntervalSince(state.startedAt), at: state.startedAt)
        exercise = state.exercise
        next = state.next
    }

    func start(seconds: TimeInterval, exercise: String, next: String, at now: Date = .now) {
        self.exercise = exercise
        self.next = next
        timer = .started(duration: seconds, at: now)
        publish()
    }

    func adjust(by seconds: TimeInterval, at now: Date = .now) {
        guard let timer else { return }
        self.timer = .started(duration: max(5, timer.remaining(at: now) + seconds), at: now)
        publish()
    }

    func skip() {
        timer = nil
        publish()
    }

    /// Takes down a countdown that ended long ago.
    func clearIfOver(at now: Date = .now) {
        if let timer, now.timeIntervalSince(timer.deadline) > Self.linger {
            skip()
        }
    }

    func change(_ change: RestChange) async {
        switch change {
        case let .add(seconds): adjust(by: seconds)
        case .skip: skip()
        }
        await pending?.value
    }

    /// Changes go out in order, so a quick second tap never loses to the first.
    private func publish() {
        let timer = timer
        let state = timer.map {
            RestActivity.ContentState(
                startedAt: $0.deadline.addingTimeInterval(-$0.duration),
                deadline: $0.deadline,
                exercise: exercise,
                next: next
            )
        }
        let previous = pending
        pending = Task {
            await previous?.value
            await Self.show(state)
            await Self.notify(state)
        }
    }

    private static func show(_ state: RestActivity.ContentState?) async {
        let running = Activity<RestActivity>.activities
        guard let state else {
            for activity in running {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.deadline, relevanceScore: 100)
        if let activity = running.first {
            await activity.update(content)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
                _ = try Activity.request(attributes: RestActivity(), content: content)
            } catch { return }
        }
    }

    /// Calls the user back when they left the app. iOS does not show it while Spindle is open.
    private static func notify(_ state: RestActivity.ContentState?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [notificationID])
        guard let state, state.deadline > .now, await SpindleNotification.isAllowed else { return }
        let content = SpindleNotification.content(
            title: "Rest is over", body: "\(state.exercise). \(state.next).", link: .training
        )
        content.categoryIdentifier = ""
        do {
            try await center.add(UNNotificationRequest(
                identifier: notificationID,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: max(1, state.deadline.timeIntervalSinceNow), repeats: false
                )
            ))
        } catch { return }
    }
}
