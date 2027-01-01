import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("The short list of the first day")
struct ShortListTests {
    @Test("The list starts without measuring, coffee and an empty stack")
    func shortStart() {
        let now = Date(timeIntervalSince1970: 1_775_030_400)
        let evaluation = DailyRoutineEvaluator.evaluate(
            archive: .empty, input: .fixture(now: now, calendar: Calendar(identifier: .gregorian))
        )
        #expect(evaluation.items.map(\.item.kind) == [
            .weighIn, .moodEnergyCheckIn, .hydrationTarget, .workoutOrMVS, .eveningCloseout,
        ])
    }

    @Test("A stack is on the list once it holds something for that part of the day", arguments: [
        (SupplementTimingSlot.morning, RoutineItemKind.morningSupplements),
        (.withMeal, .morningSupplements), (.evening, .eveningSupplements),
    ])
    func stacks(slot: SupplementTimingSlot, step: RoutineItemKind) throws {
        let magnesium = try SupplementSchedule(
            name: "Magnesium", amount: "200", unit: "mg", scheduledMinuteOfDay: 600, timingSlot: slot
        )
        let list = DailyRoutineEvaluator.list(
            .standard, wellness: WellnessRoutineSnapshot(supplements: [magnesium])
        )
        let stacks = Set(list.map(\.kind)).intersection([.morningSupplements, .eveningSupplements])
        #expect(stacks == [step])
    }
}
