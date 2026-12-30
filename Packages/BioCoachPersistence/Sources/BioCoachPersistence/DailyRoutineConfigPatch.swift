public import BioCoachDomain
import Foundation

/// Captures a single before/after value transition for conflict-safe partial undo.
public struct RoutineFieldChange<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public let previous: Value
    public let applied: Value

    public init(previous: Value, applied: Value) {
        self.previous = previous
        self.applied = applied
    }

    static func diff(_ previous: Value, _ applied: Value) -> Self? {
        previous == applied ? nil : Self(previous: previous, applied: applied)
    }

    func revert(current: Value) -> Value? {
        current == applied ? previous : nil
    }
}

/// Captures per-item field edits for conflict-safe partial undo.
public struct RoutineItemPatch: Codable, Equatable, Sendable {
    public let itemID: String
    public let cadenceDays: RoutineFieldChange<Int>?
    public let isEnabled: RoutineFieldChange<Bool>?
    public let slot: RoutineFieldChange<RoutineSlot>?

    public init(
        itemID: String,
        cadenceDays: RoutineFieldChange<Int>? = nil,
        isEnabled: RoutineFieldChange<Bool>? = nil,
        slot: RoutineFieldChange<RoutineSlot>? = nil
    ) {
        self.itemID = itemID
        self.cadenceDays = cadenceDays
        self.isEnabled = isEnabled
        self.slot = slot
    }

    var isEmpty: Bool {
        cadenceDays == nil && isEnabled == nil && slot == nil
    }

    func revert(item: RoutineItem) -> RoutineItem? {
        guard
            let nextCadence = cadenceDays.map({ $0.revert(current: item.cadenceDays) }) ?? item.cadenceDays,
            let nextEnabled = isEnabled.map({ $0.revert(current: item.isEnabled) }) ?? item.isEnabled,
            let nextSlot = slot.map({ $0.revert(current: item.slot) }) ?? item.slot
        else { return nil }
        do {
            return try RoutineItem(
                id: item.id,
                kind: item.kind,
                title: item.title,
                slot: nextSlot,
                cadenceDays: nextCadence,
                isEnabled: nextEnabled
            )
        } catch {
            return nil
        }
    }
}

/// Field-scoped diff between two `DailyRoutineConfig` values so undoing one edit
/// preserves later unrelated edits while rejecting conflicting edits to the same field.
public struct DailyRoutineConfigPatch: Codable, Equatable, Sendable {
    public let morningStartHour: RoutineFieldChange<Int>?
    public let daytimeStartHour: RoutineFieldChange<Int>?
    public let eveningStartHour: RoutineFieldChange<Int>?
    public let preferredMVSMinutes: RoutineFieldChange<Int>?
    public let dailyStepGoal: RoutineFieldChange<Int>?
    public let sleepHoursGoal: RoutineFieldChange<Double>?
    public let weeklyWorkoutTarget: RoutineFieldChange<Int>?
    public let itemPatches: [RoutineItemPatch]

    public init(
        morningStartHour: RoutineFieldChange<Int>? = nil,
        daytimeStartHour: RoutineFieldChange<Int>? = nil,
        eveningStartHour: RoutineFieldChange<Int>? = nil,
        preferredMVSMinutes: RoutineFieldChange<Int>? = nil,
        dailyStepGoal: RoutineFieldChange<Int>? = nil,
        sleepHoursGoal: RoutineFieldChange<Double>? = nil,
        weeklyWorkoutTarget: RoutineFieldChange<Int>? = nil,
        itemPatches: [RoutineItemPatch] = []
    ) {
        self.morningStartHour = morningStartHour
        self.daytimeStartHour = daytimeStartHour
        self.eveningStartHour = eveningStartHour
        self.preferredMVSMinutes = preferredMVSMinutes
        self.dailyStepGoal = dailyStepGoal
        self.sleepHoursGoal = sleepHoursGoal
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.itemPatches = itemPatches
    }
}
