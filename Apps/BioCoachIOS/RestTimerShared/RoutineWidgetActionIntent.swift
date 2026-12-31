import ActivityKit
import AppIntents
import BioCoachDomain
import BioCoachPersistence
import Foundation
import WidgetKit

struct RoutineWidgetActionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Update your BioCoach routine"
    static let openAppWhenRun = false

    @Parameter(title: "Action") var action: String

    init() {}

    init(action: String) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        let now = Date.now
        switch action {
        case "water":
            _ = try await WellnessRoutineRepository.local.logConfiguredWater(at: now)
        case "supplements":
            _ = try await WellnessRoutineRepository.local.logAllDueSupplements(on: now, calendar: .current)
        case let value where value.hasPrefix("complete:"):
            try await completeStep(String(value.dropFirst("complete:".count)), at: now)
        default:
            return .result()
        }
        WidgetCenter.shared.reloadTimelines(ofKind: TodayWidgetSnapshot.widgetKind)
        return .result()
    }

    private func completeStep(_ id: String, at date: Date) async throws {
        let file = TodayWidgetSnapshot.sharedFile
        var snapshot = TodayWidgetSnapshot.load(from: file)
        let active = Activity<RoutineActivityAttributes>.activities.filter {
            $0.content.state.pendingIDs.first == id && ($0.content.staleDate ?? .distantFuture) > date
        }
        let widgetStep = snapshot?.summary(for: date, calendar: .current)?.steps.first?.id
        guard widgetStep == id || !active.isEmpty else { return }
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        let repository = DailyRoutineRepository.local
        guard let item = try await repository.loadArchive().config.items.first(where: {
            $0.id == id && $0.isEnabled
        }), try await repository.replaceItemStatus(itemID: id, dayID: dayID, to: .completed, ifCurrent: .open)
        else { return }
        snapshot?.removeStep(id)
        if let file, let snapshot {
            _ = try snapshot.writeIfChanged(to: file)
        }
        if
            active.contains(where: { $0.content.state.remaining == 1 })
            || (widgetStep == id && snapshot?.summary(for: date, calendar: .current)?.steps.isEmpty == true)
        {
            RoutineReminders.clear(item.slot, on: date, calendar: .current)
        }
        for activity in active {
            let previous = activity.content.state
            let state = RoutineActivityAttributes.ContentState(
                completed: previous.completed + 1,
                pendingIDs: previous.pendingIDs.filter { $0 != id }
            )
            if state.pendingIDs.isEmpty {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                await activity.update(.init(state: state, staleDate: activity.content.staleDate))
            }
        }
    }
}
