import BioCoachAnalytics
import BioCoachDomain
import Testing

@Suite("Finished routine slots")
struct DailyRoutineFinishedSlotTests {
    private func item(_ slot: RoutineSlot, _ status: RoutineItemStatus) throws -> EvaluatedRoutineItem {
        let template = try #require(DailyRoutineConfig.standard.items.first { $0.slot == slot })
        return EvaluatedRoutineItem(item: template, status: status, detailText: "")
    }

    @Test("A slot is finished once nothing in it is due, counting skipped and later items")
    func finishedSlots() throws {
        let evaluation = try DailyRoutineEvaluation(dayID: "2026-12-31", activeSlot: .evening, items: [
            item(.morning, .completedManual), item(.morning, .due),
            item(.evening, .skipped), item(.evening, .notDueYet(daysUntilDue: 3)),
        ])
        #expect(evaluation.finishedSlots == [.daytime, .evening])
    }
}
