import SpindleAnalytics
import Testing

@Suite("What a routine status means")
struct RoutineItemStatusTests {
    @Test("Each status is either left to do, finished, or waiting", arguments: [
        (RoutineItemStatus.due, true, false, false),
        (.completedAuto, false, true, true),
        (.completedManual, false, true, true),
        (.skipped, false, false, true),
        (.notDueYet(daysUntilDue: 2), false, false, false),
    ])
    func meaning(status: RoutineItemStatus, isDue: Bool, isCompleted: Bool, isDoneOrSkipped: Bool) {
        #expect(status.isDueNow == isDue)
        #expect(status.isCompleted == isCompleted)
        #expect(status.isDoneOrSkipped == isDoneOrSkipped)
    }
}
