import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func applyRoutineItemState(
        _ nextState: RoutineOverrideState,
        itemID: String,
        dayID: String
    ) async -> Bool {
        switch nextState {
        case .completed: await dailyRoutine.markCompleted(itemID: itemID, dayID: dayID)
        case .skipped: await dailyRoutine.markSkipped(itemID: itemID, dayID: dayID)
        case .open: await dailyRoutine.clearOverride(itemID: itemID, dayID: dayID)
        }
    }

    func resolveRoutineDate(rawDate: BYOKJSONValue?) -> Date? {
        guard let rawDate else { return health.now() }
        guard let text = rawDate.stringValue else { return nil }
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard
            parts.count == 3,
            parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            parts.allSatisfy({ $0.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 } }),
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let candidate = health.calendar.date(from: comps) else { return nil }
        let roundTrip = health.calendar.dateComponents([.year, .month, .day], from: candidate)
        guard roundTrip.year == year, roundTrip.month == month, roundTrip.day == day else { return nil }
        return candidate
    }

    func undoDailyRoutinePayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "restore_daily_routine_config": await undoRestoreDailyRoutineConfig(base64: value)
        case "restore_daily_routine_item": await undoRestoreDailyRoutineItem(base64: value)
        default: nil
        }
    }

    private func undoRestoreDailyRoutineConfig(base64: String) async -> Bool {
        guard let patch: DailyRoutineConfigPatch = decodeUndoPayload(base64: base64) else { return false }
        let ok = await dailyRoutine.revertConfigPatch(patch)
        if ok {
            onDataChanged()
        }
        return ok
    }

    private func undoRestoreDailyRoutineItem(base64: String) async -> Bool {
        guard let snap: RoutineItemStatusUndo = decodeUndoPayload(base64: base64) else { return false }
        let ok = await dailyRoutine.replaceItemStatus(
            itemID: snap.itemID,
            dayID: snap.dayID,
            to: snap.previous,
            ifCurrent: snap.applied
        )
        if ok {
            onDataChanged()
        }
        return ok
    }

    func exactWholeInt(from raw: BYOKJSONValue) -> Int? {
        guard
            let doubleVal = raw.doubleValue,
            doubleVal.isFinite,
            doubleVal.rounded(.towardZero) == doubleVal
        else { return nil }
        return raw.intValue
    }

    func optionalInt(_ key: String, in args: [String: BYOKJSONValue]) throws -> Int? {
        guard let raw = args[key], raw != .null else { return nil }
        guard let value = exactWholeInt(from: raw) else {
            throw DomainValidationError.outOfRange(field: key, value: 0, min: 0, max: 0)
        }
        return value
    }

    func optionalDouble(_ key: String, in args: [String: BYOKJSONValue]) throws -> Double? {
        guard let raw = args[key], raw != .null else { return nil }
        guard let value = raw.doubleValue, value.isFinite else {
            throw DomainValidationError.outOfRange(field: key, value: 0, min: 0, max: 0)
        }
        return value
    }

    func optionalBool(_ key: String, in args: [String: BYOKJSONValue]) throws -> Bool? {
        guard let raw = args[key], raw != .null else { return nil }
        guard let value = raw.boolValue else {
            throw DomainValidationError.outOfRange(field: key, value: 0, min: 0, max: 1)
        }
        return value
    }

    func optionalSlot(_ key: String, in args: [String: BYOKJSONValue]) throws -> RoutineSlot? {
        guard let raw = args[key], raw != .null else { return nil }
        guard let text = raw.stringValue, let slot = RoutineSlot(rawValue: text) else {
            throw DomainValidationError.outOfRange(field: key, value: 0, min: 0, max: 2)
        }
        return slot
    }
}
