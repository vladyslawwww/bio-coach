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
}
