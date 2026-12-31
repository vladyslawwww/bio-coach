import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Routine steps completed from a widget")
struct DailyRoutineExternalCompletionTests {
    private let morning = Date(timeIntervalSince1970: 1_772_953_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func evaluate(
        _ wellness: WellnessRoutineSnapshot,
        overrides: [String: RoutineDayOverride] = [:]
    ) -> DailyRoutineEvaluation {
        DailyRoutineEvaluator.evaluateWithoutHealthData(
            archive: DailyRoutineArchive(config: .standard, dayOverrides: overrides),
            wellness: wellness,
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: morning,
            calendar: calendar
        )
    }

    private func completedKinds(_ wellness: WellnessRoutineSnapshot) -> [RoutineItemKind] {
        evaluate(wellness).items.filter(\.status.isCompleted).map(\.item.kind)
    }

    @Test("Logging the evening stack finishes the evening only when its other steps are handled")
    func finishedSlot() throws {
        let magnesium = try SupplementSchedule(
            name: "Magnesium", amount: "200", unit: "mg", scheduledMinuteOfDay: 1260, timingSlot: .evening
        )
        let log = try SupplementIntakeLog(
            scheduleID: magnesium.id,
            scheduleName: magnesium.name,
            amount: "200",
            unit: "mg",
            loggedAt: morning
        )
        let wellness = WellnessRoutineSnapshot(supplementStack: [magnesium], supplementLogs: [log])
        #expect(evaluate(wellness).finishedSlots.isEmpty)
        let dayID = DailyHealthSnapshot.dayIdentifier(for: morning, calendar: calendar)
        let closeout = RoutineDayOverride(dayID: dayID, skippedItemIDs: ["eveningCloseout"])
        #expect(evaluate(wellness, overrides: [dayID: closeout]).finishedSlots == [.evening])
    }

    @Test("Taking a stack completes only the steps whose supplements are all logged today")
    func supplements() throws {
        let creatine = try SupplementSchedule(
            name: "Creatine", amount: "5", unit: "g", scheduledMinuteOfDay: 480, timingSlot: .morning
        )
        let magnesium = try SupplementSchedule(
            name: "Magnesium", amount: "200", unit: "mg", scheduledMinuteOfDay: 1260, timingSlot: .evening
        )
        let log = try SupplementIntakeLog(
            scheduleID: creatine.id, scheduleName: creatine.name, amount: "5", unit: "g", loggedAt: morning
        )
        let stack = [creatine, magnesium]
        #expect(completedKinds(WellnessRoutineSnapshot(supplementStack: stack)).isEmpty)
        #expect(completedKinds(WellnessRoutineSnapshot(supplementStack: stack, supplementLogs: [log]))
            == [.morningSupplements])
    }

    @Test("Water completes the hydration step only once the target is reached")
    func hydration() throws {
        func bottle(_ amount: Int) throws -> WellnessRoutineSnapshot {
            try WellnessRoutineSnapshot(waterLogs: [
                WaterIntakeLog(amountMillilitres: amount, loggedAt: morning, entryKind: .customAmount),
            ])
        }
        #expect(try completedKinds(bottle(500)).isEmpty)
        #expect(try completedKinds(bottle(5000)) == [.hydrationTarget])
    }
}
