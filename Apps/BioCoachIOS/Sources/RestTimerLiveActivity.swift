import ActivityKit
import Foundation

struct RestTimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var deadline: Date?
    }

    var exerciseName: String
}

@MainActor
final class RestTimerLiveActivity {
    private var activity: Activity<RestTimerActivityAttributes>?

    var isAvailable: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start(deadline: Date, exerciseName: String) async {
        guard isAvailable else {
            return
        }
        let attributes = RestTimerActivityAttributes(exerciseName: exerciseName)
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: deadline),
            staleDate: nil
        )
        do {
            activity = try await Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            activity = nil
        }
    }

    func restart(deadline: Date) async {
        guard let activity else {
            return
        }
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: deadline),
            staleDate: nil
        )
        await activity.update(content)
    }

    func end() async {
        guard let activity else {
            return
        }
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: nil),
            staleDate: nil
        )
        await activity.end(content, dismissalPolicy: .immediate)
        self.activity = nil
    }
}
