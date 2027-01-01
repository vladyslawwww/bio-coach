import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Wind-down protection")
struct SleepWindDownPlannerTests {
    private let now = Date(timeIntervalSince1970: 1_760_000_000)

    private func hours(_ value: Double) -> Date {
        now + value * 3600
    }

    private func block(_ kind: PlannedActivityKind, _ start: Double, _ end: Double) -> PlannedActivityBlock {
        PlannedActivityBlock(
            activityKind: kind, startDate: hours(start), endDate: hours(end), notes: "Keep this"
        )
    }

    private var windDown: DateInterval {
        DateInterval(start: hours(6), duration: 3600)
    }

    @Test("AC-2: flexible plans move to free time before the wind-down and the gym stays")
    func movesFlexiblePlans() throws {
        let gym = block(.gym, 6, 6.5)
        let walk = block(.walk, 6.5, 6.75)
        let conditioning = block(.conditioning, 5.75, 6.25)
        let earlier = block(.standingBreak, 1, 1.25)

        let moved = try #require(SleepWindDownPlanner.plan(
            windDown: windDown,
            activities: [gym, walk, conditioning, earlier],
            busy: [DateInterval(start: now, end: hours(1))],
            now: now
        ))

        #expect(moved.map(\.id) == [conditioning.id, walk.id])
        #expect(moved.map(\.startDate) == [hours(1.25), hours(1.75)])
        #expect(moved.map(\.durationMinutes) == [30, 15])
        #expect(moved.allSatisfy { $0.notes == "Keep this" })
    }

    @Test("A walk with no free time before the wind-down keeps every plan in place")
    func refusesWhenFull() {
        #expect(SleepWindDownPlanner.plan(
            windDown: windDown,
            activities: [block(.gym, 0, 6), block(.walk, 6, 6.5)],
            busy: [],
            now: now
        ) == nil)
    }

    @Test("Plans that only touch the wind-down, or are already over, stay where they are")
    func leavesOthers() {
        let plans = [block(.walk, 5, 6), block(.walk, 7, 8)]
        #expect(SleepWindDownPlanner.plan(
            windDown: windDown, activities: plans, busy: [], now: now
        )?.isEmpty == true)
        #expect(SleepWindDownPlanner.plan(
            windDown: windDown, activities: [block(.walk, 6, 6.25)], busy: [], now: hours(6.25)
        )?.isEmpty == true)
    }

    @Test("Plans never move into the past or more than twelve hours earlier")
    func searchWindow() {
        let late = DateInterval(start: hours(20), duration: 3600)
        #expect(SleepWindDownPlanner.searchWindow(before: late, now: now).start == hours(8))
        #expect(SleepWindDownPlanner.searchWindow(before: windDown, now: now).start == now)
        #expect(SleepWindDownPlanner.searchWindow(before: windDown, now: hours(6.5)).duration == 0)
    }
}
