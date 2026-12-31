import ActivityKit
import AppIntents
import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation
import WidgetKit

extension Notification.Name {
    /// Posted in the app's process when a widget or Live Activity changed routine data on disk.
    static let bioCoachRoutineChangedExternally = Notification.Name("biocoach.routine.changedExternally")
}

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
            try await finishWellnessSteps(at: now)
        case "supplements":
            _ = try await WellnessRoutineRepository.local.logAllDueSupplements(on: now, calendar: .current)
            try await finishWellnessSteps(at: now)
        case let value where value.hasPrefix("complete:"):
            try await completeStep(String(value.dropFirst("complete:".count)), at: now)
        default:
            return .result()
        }
        NotificationCenter.default.post(name: .bioCoachRoutineChangedExternally, object: nil)
        WidgetCenter.shared.reloadTimelines(ofKind: TodayWidgetSnapshot.widgetKind)
        return .result()
    }

    private func activities(at date: Date) -> [Activity<RoutineActivityAttributes>] {
        Activity<RoutineActivityAttributes>.activities.filter {
            ($0.content.staleDate ?? .distantFuture) > date
        }
    }

    private func completeStep(_ id: String, at date: Date) async throws {
        let snapshot = TodayWidgetSnapshot.load(from: TodayWidgetSnapshot.sharedFile)
        guard
            snapshot?.summary(for: date, calendar: .current)?.steps.first?.id == id
            || activities(at: date).contains(where: { $0.content.state.pendingIDs.first == id })
        else { return }
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        let repository = DailyRoutineRepository.local
        guard let item = try await repository.loadArchive().config.items.first(where: {
            $0.id == id && $0.isEnabled
        }), try await repository.replaceItemStatus(itemID: id, dayID: dayID, to: .completed, ifCurrent: .open)
        else { return }
        try await finish([item], at: date)
    }

    /// Water and supplements can complete routine steps without the user ticking them off.
    private func finishWellnessSteps(at date: Date) async throws {
        try await finish(
            DailyRoutineEvaluator.itemsCompletedByWellness(
                archive: DailyRoutineRepository.local.loadArchive(),
                wellness: WellnessRoutineRepository.local.snapshot(),
                referenceDate: date,
                calendar: .current
            ),
            at: date
        )
    }

    /// Updates the widget, Live Activity and reminder for finished steps while the app is closed.
    private func finish(_ items: [RoutineItem], at date: Date) async throws {
        for (slot, slotItems) in Dictionary(grouping: items, by: \.slot) {
            let ids = Set(slotItems.map(\.id))
            var isSlotFinished = false
            if
                let file = TodayWidgetSnapshot.sharedFile,
                var snapshot = TodayWidgetSnapshot.load(from: file)
            {
                isSlotFinished = snapshot.removeSteps(ids, on: date, calendar: .current)
                _ = try snapshot.writeIfChanged(to: file)
            }
            for activity in activities(at: date) {
                let previous = activity.content.state
                let pending = previous.pendingIDs.filter { !ids.contains($0) }
                guard pending != previous.pendingIDs else { continue }
                if pending.isEmpty {
                    isSlotFinished = true
                    await activity.end(nil, dismissalPolicy: .immediate)
                } else {
                    let state = RoutineActivityAttributes.ContentState(
                        completed: previous.completed + previous.remaining - pending.count,
                        pendingIDs: pending
                    )
                    await activity.update(.init(state: state, staleDate: activity.content.staleDate))
                }
            }
            if isSlotFinished {
                RoutineReminders.clear(slot, on: date, calendar: .current)
            }
        }
    }
}
