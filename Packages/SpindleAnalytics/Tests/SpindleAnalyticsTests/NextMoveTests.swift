import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("What a goal asks for, once steps are skipped or a target is passed")
struct NextMoveTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// 2025-10-09 08:53 UTC, a morning.
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let dayID = "2025-10-09"

    private func input(
        calories: Int = 1000, protein: Double = 50, water: Int? = nil, paused: Bool = false
    ) throws -> HistoricalAnalytics3DEngine.Input {
        let snapshot = DailyHealthSnapshot(
            id: dayID,
            day: calendar.startOfDay(for: now),
            steps: 2000,
            activeEnergyKcal: 0,
            sleep: nil,
            nutrition: DailyNutrition(
                caloriesKcal: calories,
                proteinGrams: protein,
                carbsGrams: 100,
                fatGrams: 50,
                targetCaloriesKcal: 2000,
                targetProteinGrams: 150
            ),
            mood: nil
        )
        return try .init(
            workouts: [],
            healthSnapshots: [snapshot],
            wellnessSnapshot: WellnessRoutineSnapshot(
                waterLogs: water.map { try [WaterIntakeLog(amountMillilitres: $0, loggedAt: now)] } ?? [],
                routinePauses: paused
                    ? [RoutinePause(firstDay: now, lastDay: now.addingTimeInterval(86400))] : []
            ),
            measurements: MeasurementCheckInSnapshot(),
            cardio: [],
            referenceDate: now,
            calendar: calendar
        )
    }

    private func archive(skipping ids: [RoutineItemKind] = []) -> DailyRoutineArchive {
        let items = DailyRoutineConfig.standard.items.filter { ids.contains($0.kind) }.map(\.id)
        return DailyRoutineArchive(
            dayOverrides: [dayID: RoutineDayOverride(dayID: dayID, skippedItemIDs: items)]
        )
    }

    private func glance(
        _ input: HistoricalAnalytics3DEngine.Input, skipping ids: [RoutineItemKind] = []
    ) -> TodayGlance {
        TodayGlance(archive: archive(skipping: ids), input: input)
    }

    private func food(
        _ input: HistoricalAnalytics3DEngine.Input,
        skipping ids: [RoutineItemKind] = []
    ) -> NextAction? {
        glance(input, skipping: ids).goals.first { $0.pillar == .food }?.next
    }

    @Test("Food asks to eat until calories are over, and water is a drink")
    func food() throws {
        #expect(try food(input()) == .eat)
        #expect(try food(input(calories: 2600)) == nil)
        #expect(try food(input(calories: 2100)) == nil)
        #expect(try food(input(calories: 2600, water: 250)) == .drink)
        #expect(try food(input(calories: 2000, protein: 160, water: 250)) == .drink)
        #expect(try food(input(calories: 2600, water: 250), skipping: [.hydrationTarget]) == nil)
    }

    @Test("A skipped step is not asked for again by its goal")
    func skipped() throws {
        func next(_ pillar: PillarKind, skipping kinds: [RoutineItemKind]) throws -> NextAction? {
            try glance(input(), skipping: kinds).goals.first { $0.pillar == pillar }?.next
        }
        #expect(try next(.strength, skipping: []) == .train)
        #expect(try next(.strength, skipping: [.workoutOrMVS]) == nil)
        #expect(try next(.mind, skipping: []) == .checkIn)
        #expect(try next(.mind, skipping: [.moodEnergyCheckIn]) == nil)
        #expect(try next(.movement, skipping: [.workoutOrMVS]) == .walk)
        #expect(try next(.sleep, skipping: []) == nil)
    }

    @Test("A step ticked off by hand counts as done for today")
    func ticked() throws {
        let workout = DailyRoutineConfig.standard.items.filter { $0.kind == .workoutOrMVS }.map(\.id)
        let archive = DailyRoutineArchive(
            dayOverrides: [dayID: RoutineDayOverride(dayID: dayID, completedItemIDs: workout)]
        )
        let goals = try TodayGlance(archive: archive, input: input()).goals
        #expect(goals.first { $0.pillar == .strength }?.next == nil)
    }

    @Test("Once the day is closed, no goal asks for anything")
    func closed() throws {
        #expect(try glance(input(), skipping: [.eveningCloseout]).goals.allSatisfy { $0.next == nil })
    }

    @Test("The day screen and the widgets say the same", arguments: [false, true])
    func sameWords(paused: Bool) throws {
        let input = try input(paused: paused)
        let archive = archive()
        let day = SpindleDay.build(
            input: input, routine: DailyRoutineEvaluator.evaluate(archive: archive, input: input)
        )
        #expect(day.next == TodayGlance(archive: archive, input: input).next(at: now))
        #expect((day.nextItem == nil) == paused)
        #expect((day.next.headline == "Your routine is paused.") == paused)
    }
}
