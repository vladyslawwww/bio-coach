import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Building the day for widgets and watch faces")
struct TodayGlanceBuildTests {
    /// 2025-10-09 08:53 UTC, a morning.
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func upcoming(
        _ wellness: WellnessRoutineSnapshot, archive: DailyRoutineArchive = .empty
    ) -> [TodayGlance] {
        TodayGlance.upcoming(
            archive: archive,
            input: .init(
                workouts: [],
                healthSnapshots: [],
                wellnessSnapshot: wellness,
                measurements: MeasurementCheckInSnapshot(),
                cardio: [],
                referenceDate: now,
                calendar: calendar
            ),
            look: .light,
            isCalm: true
        )
    }

    private func supplement(_ slot: SupplementTimingSlot) throws -> SupplementSchedule {
        try SupplementSchedule(
            name: "Creatine", amount: "5", unit: "g", scheduledMinuteOfDay: 480, timingSlot: slot
        )
    }

    @Test("Tomorrow starts fresh, so a widget is right before the app is opened")
    func todayAndTomorrow() throws {
        let archive = DailyRoutineArchive(config: .standard, dayOverrides: [
            "2025-10-09": RoutineDayOverride(dayID: "2025-10-09", completedItemIDs: ["eveningCloseout"]),
        ])
        let yesterday = try WaterIntakeLog(
            amountMillilitres: 750, loggedAt: calendar.startOfDay(for: now) - 1
        )
        let today = try WaterIntakeLog(amountMillilitres: 500, loggedAt: now)
        let days = upcoming(WellnessRoutineSnapshot(waterLogs: [yesterday, today]), archive: archive)

        #expect(days.map(\.dayID) == ["2025-10-09", "2025-10-10"])
        #expect(days.map(\.water.loggedMillilitres) == [500, 0])
        #expect(days.map { $0.steps.contains { $0.id == "eveningCloseout" } } == [false, true])
        #expect(days[0].goals.map(\.pillar) == PillarKind.allCases)
        #expect(days.map(\.look) == [.light, .light])
        #expect(days.map(\.isCalm) == [true, true])
    }

    @Test("Each part of the day starts at its own hour, and the night belongs to the evening")
    func slotStarts() {
        let day = upcoming(WellnessRoutineSnapshot())[0]
        let midnight = calendar.startOfDay(for: now)
        let config = DailyRoutineConfig.standard
        #expect(day.slotStarts == [
            .init(slot: config.activeSlot(at: midnight, calendar: calendar), date: midnight),
            .init(slot: .morning, date: midnight + Double(config.morningStartHour) * 3600),
            .init(slot: .daytime, date: midnight + Double(config.daytimeStartHour) * 3600),
            .init(slot: .evening, date: midnight + Double(config.eveningStartHour) * 3600),
        ])
        #expect(day.steps(at: now).allSatisfy { $0.slot == .morning })
        #expect(!day.steps(at: now).isEmpty)
    }

    @Test("A paused day asks for nothing, and the day after the pause does again")
    func paused() throws {
        let pause = try RoutinePause(firstDay: now, lastDay: now)
        let days = upcoming(WellnessRoutineSnapshot(routinePauses: [pause]))
        #expect(days.map(\.isPaused) == [true, false])
        #expect(days[0].steps.isEmpty)
        #expect(!days[1].steps.isEmpty)
    }

    @Test("A stack can be finished with a tap only when it holds supplements")
    func stacks() throws {
        func taps(_ supplements: [SupplementSchedule]) -> [String: Bool] {
            let steps = upcoming(WellnessRoutineSnapshot(supplements: supplements))[0].steps
            return Dictionary(uniqueKeysWithValues: steps.map { ($0.id, $0.finishesWithTap) })
        }
        #expect(taps([])["eveningSupplements"] == false)
        #expect(try taps([supplement(.morning)])["eveningSupplements"] == false)
        #expect(try taps([supplement(.withMeal)])["morningSupplements"] == true)
        #expect(try taps([supplement(.evening)])["eveningSupplements"] == true)
        #expect(taps([])["weighIn"] == false)
        #expect(taps([])["eveningCloseout"] == true)
    }
}
