import ActivityKit
import AppIntents
import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import WidgetKit

extension Notification.Name {
    /// Posted in the app's process when a widget or Live Activity changed routine data on disk.
    static let spindleRoutineChangedExternally = Notification.Name("spindle.routine.changedExternally")
}

struct RoutineWidgetActionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Update your Spindle routine"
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
            _ = try await WellnessRoutineRepository.local.update { try $0.logBottle(at: now) }
        case "supplements":
            _ = try await WellnessRoutineRepository.local.update {
                try $0.logDueSupplements(in: Set(SupplementTimingSlot.allCases), on: now, calendar: .current)
            }
        case let value where value.hasPrefix("complete:"):
            try await completeStep(String(value.dropFirst("complete:".count)), at: now)
        default:
            return .result()
        }
        try await syncSurfaces(at: now)
        NotificationCenter.default.post(name: .spindleRoutineChangedExternally, object: nil)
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
        guard try await repository.loadArchive().config.items.contains(where: { $0.id == id && $0.isEnabled })
        else { return }
        _ = try await repository.replaceItemStatus(
            itemID: id, dayID: dayID, to: .completed, ifCurrent: .open
        )
    }

    /// Updates the widget, Live Activity and reminders for finished steps while the app is closed.
    /// Logging water or supplements can finish steps too, without the user ticking them off.
    private func syncSurfaces(at date: Date) async throws {
        let wellness = try await WellnessRoutineRepository.local.snapshot()
        let evaluation = try await DailyRoutineEvaluator.evaluateWithoutHealthData(
            archive: DailyRoutineRepository.local.loadArchive(),
            wellness: wellness,
            measurements: MeasurementCheckInRepository.local.snapshot(),
            referenceDate: date,
            calendar: .current
        )
        var finishedSlots = evaluation.finishedSlots
        let done = evaluation.items.filter(\.status.isDoneOrSkipped)
        if
            let file = TodayWidgetSnapshot.sharedFile,
            var snapshot = TodayWidgetSnapshot.load(from: file)
        {
            let steps = snapshot.summary(for: date, calendar: .current)?.steps.map(\.id) ?? []
            let slots = evaluation.items.filter { steps.contains($0.id) }.map(\.item.slot)
            if snapshot.removeSteps(Set(done.map(\.id)), on: date, calendar: .current) {
                finishedSlots.formUnion(slots)
            }
            _ = try snapshot.writeIfChanged(to: file)
        }
        for activity in activities(at: date) {
            let previous = activity.content.state
            let pending = previous.pendingIDs.filter { id in !done.contains { $0.id == id } }
            guard pending != previous.pendingIDs else { continue }
            if pending.isEmpty {
                finishedSlots.formUnion(activity.attributes.routineSlot.map { [$0] } ?? [])
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                let state = RoutineActivityAttributes.ContentState(
                    completed: previous.completed + previous.remaining - pending.count,
                    pendingIDs: pending
                )
                await activity.update(.init(state: state, staleDate: activity.content.staleDate))
            }
        }
        for slot in finishedSlots {
            await RoutineReminders.restoreOtherDays(
                slot, pauses: wellness.routinePauses, on: date, calendar: .current
            )
            RoutineReminders.clear(slot, on: date, calendar: .current)
        }
    }
}
