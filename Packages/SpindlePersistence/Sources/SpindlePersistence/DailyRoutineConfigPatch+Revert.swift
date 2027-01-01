import Foundation
public import SpindleDomain

public extension DailyRoutineConfigPatch {
    static func diff(from previous: DailyRoutineConfig, to applied: DailyRoutineConfig) -> Self {
        let appliedByID = Dictionary(
            applied.items.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let patches = previous.items.compactMap { old -> RoutineItemPatch? in
            guard let next = appliedByID[old.id] else { return nil }
            let patch = RoutineItemPatch(
                itemID: old.id,
                cadenceDays: .diff(old.cadenceDays, next.cadenceDays),
                isEnabled: .diff(old.isEnabled, next.isEnabled),
                slot: .diff(old.slot, next.slot)
            )
            return patch.isEmpty ? nil : patch
        }
        return Self(
            morningStartHour: .diff(previous.morningStartHour, applied.morningStartHour),
            daytimeStartHour: .diff(previous.daytimeStartHour, applied.daytimeStartHour),
            eveningStartHour: .diff(previous.eveningStartHour, applied.eveningStartHour),
            preferredMVSMinutes: .diff(previous.preferredMVSMinutes, applied.preferredMVSMinutes),
            itemPatches: patches
        )
    }

    func reverting(from current: DailyRoutineConfig) -> DailyRoutineConfig? {
        guard
            let morning = resolve(morningStartHour, current: current.morningStartHour),
            let daytime = resolve(daytimeStartHour, current: current.daytimeStartHour),
            let evening = resolve(eveningStartHour, current: current.eveningStartHour),
            let mvs = resolve(preferredMVSMinutes, current: current.preferredMVSMinutes),
            let items = revertItems(current.items)
        else { return nil }
        do {
            return try DailyRoutineConfig(
                morningStartHour: morning,
                daytimeStartHour: daytime,
                eveningStartHour: evening,
                items: items,
                pillarThresholds: current.pillarThresholds,
                preferredMVSMinutes: mvs
            )
        } catch {
            return nil
        }
    }

    private func resolve<T: Equatable>(_ change: RoutineFieldChange<T>?, current: T) -> T? {
        guard let change else { return current }
        return change.revert(current: current)
    }

    private func revertItems(_ current: [RoutineItem]) -> [RoutineItem]? {
        let patchByID = Dictionary(
            itemPatches.map { ($0.itemID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var result: [RoutineItem] = []
        var appliedCount = 0
        for item in current {
            if let patch = patchByID[item.id] {
                guard let reverted = patch.revert(item: item) else { return nil }
                result.append(reverted)
                appliedCount += 1
            } else {
                result.append(item)
            }
        }
        guard appliedCount == patchByID.count else { return nil }
        return result
    }
}
