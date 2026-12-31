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

    private func completedKinds(_ wellness: WellnessRoutineSnapshot) -> [RoutineItemKind] {
        DailyRoutineEvaluator.itemsCompletedByWellness(
            archive: DailyRoutineArchive(config: .standard),
            wellness: wellness,
            referenceDate: morning,
            calendar: calendar
        ).map(\.kind)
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
