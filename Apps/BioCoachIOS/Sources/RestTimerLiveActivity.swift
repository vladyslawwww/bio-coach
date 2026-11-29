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
    private var activityID: String?

    var isAvailable: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start(deadline: Date, exerciseName: String) {
        guard isAvailable else {
            return
        }
        let attributes = RestTimerActivityAttributes(exerciseName: exerciseName)
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: deadline),
            staleDate: nil
        )
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            activityID = activity.id
        } catch {
            activityID = nil
        }
    }

    func restart(deadline: Date) async {
        guard let activityID else {
            return
        }
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: deadline),
            staleDate: nil
        )
        await Self.update(activityID: activityID, content: content)
    }

    func end() async {
        guard let activityID else {
            return
        }
        self.activityID = nil
        let content = ActivityContent(
            state: RestTimerActivityAttributes.ContentState(deadline: nil),
            staleDate: nil
        )
        await Self.end(activityID: activityID, content: content)
    }

    nonisolated static func update(
        activityID: String,
        content: ActivityContent<RestTimerActivityAttributes.ContentState>
    ) async {
        guard let activity = Activity<RestTimerActivityAttributes>.activities.first(where: {
            $0.id == activityID
        }) else {
            return
        }
        await activity.update(content)
    }

    nonisolated static func end(
        activityID: String,
        content: ActivityContent<RestTimerActivityAttributes.ContentState>
    ) async {
        guard let activity = Activity<RestTimerActivityAttributes>.activities.first(where: {
            $0.id == activityID
        }) else {
            return
        }
        await activity.end(content, dismissalPolicy: .immediate)
    }
}
