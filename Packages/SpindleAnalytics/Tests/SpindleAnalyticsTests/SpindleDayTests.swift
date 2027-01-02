import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Spindle day and pillar strands")
struct SpindleDayTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    /// 2025-10-09 08:53 UTC, a morning.
    private let now = Date(timeIntervalSince1970: 1_760_000_000)

    private func day(_ offset: Int) -> Date {
        now.addingTimeInterval(Double(offset) * 86400)
    }

    private func snapshot(
        _ offset: Int,
        steps: Int = 0,
        sleep: Double? = nil,
        protein: Double? = nil,
        calories: Int = 2000,
        mood: Bool = false
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day(offset), calendar: calendar),
            day: calendar.startOfDay(for: day(offset)),
            steps: steps,
            activeEnergyKcal: 0,
            sleep: sleep.map { SleepRecord(durationHours: $0, bedtimeHour24: 23) },
            nutrition: protein.map {
                DailyNutrition(
                    caloriesKcal: calories,
                    proteinGrams: $0,
                    carbsGrams: 200,
                    fatGrams: 60,
                    targetCaloriesKcal: 2300,
                    targetProteinGrams: 150,
                    source: .fitatuImport
                )
            },
            mood: mood ? MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2) : nil
        )
    }

    private func workout(_ offset: Int, sets: Int = 3) throws -> WorkoutSession {
        try WorkoutSession(
            startedAt: day(offset).addingTimeInterval(-3600),
            durationMinutes: 30,
            sets: (0 ..< sets).map { _ in
                try ExerciseSetLog(
                    exerciseName: "Bench Press",
                    loadKg: 60,
                    reps: 8,
                    rir: 2,
                    mindMuscleConnection: 3,
                    perceivedTension: 3
                )
            }
        )
    }

    private func input(
        _ snapshots: [DailyHealthSnapshot], workouts: [WorkoutSession] = []
    ) -> HistoricalAnalytics3DEngine.Input {
        .init(
            workouts: workouts,
            healthSnapshots: snapshots,
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            cardio: [],
            referenceDate: now,
            calendar: calendar
        )
    }

    private func build(_ input: HistoricalAnalytics3DEngine.Input) -> SpindleDay {
        SpindleDay.build(
            input: input,
            routine: DailyRoutineEvaluator.evaluate(archive: DailyRoutineArchive(), input: input)
        )
    }

    private func shortNight(_ snapshots: [DailyHealthSnapshot]) -> String? {
        TodayGlance(archive: DailyRoutineArchive(), input: input(snapshots)).shortNight
    }

    private func known(_ day: SpindleDay) -> [SpindleBand] {
        day.bands.filter { $0.progress != nil }
    }

    @Test func startsWithNoBandsAndOneInvitation() {
        let day = build(input([]))
        #expect(day.bands.count == 5)
        #expect(known(day).isEmpty)
        #expect(day.next.headline == "Start with one thing.")
        #expect(day.nextItem != nil)
    }

    @Test func aBandAppearsOnceItsPillarHasDataAndOpensAgainNextDay() throws {
        let day = try build(input([snapshot(-3, protein: 140)], workouts: [workout(-9)]))
        #expect(known(day).map(\.pillar) == [.food, .strength])
        #expect(known(day).allSatisfy { $0.progress == 0 })
        #expect(day.next.headline == "Time to weigh in.")
    }

    @Test func oldDataNoLongerCountsAsKnown() {
        let day = build(input([snapshot(-40, steps: 9000)]))
        #expect(known(day).isEmpty)
    }

    @Test func partialBandsNeverLookFinished() throws {
        let day = build(input([snapshot(0, steps: 7900, sleep: 6.9)]))
        let sleep = try #require(day.bands.first { $0.pillar == .sleep })
        #expect(sleep.progress == 0.95)
        #expect(!sleep.isWound)
        #expect(!day.isCovered)
        #expect(day.listTitle(open: 7) == "Today's list, 7 left")
    }

    @Test func fiveWoundBandsNeedNothingElse() throws {
        let today = snapshot(0, steps: 9000, sleep: 7.5, protein: 150, calories: 2300, mood: true)
        let day = try build(input([today], workouts: [workout(0)]))
        #expect(day.bands.count { $0.isWound } == 5)
        #expect(day.next.headline == "Today is covered.")
        #expect(day.isCovered)
        #expect(day.listTitle(open: 7) == "Today's list, 7 optional")
        #expect(day.listTitle(open: 0) == "Today's list")
    }

    @Test func yourUsualReachesBackExactlyTwoWeeks() {
        let tonight = snapshot(0, sleep: 6)
        let inReach = (-14 ... -10).map { snapshot($0, sleep: 7.5) }
        #expect(shortNight(inReach + [tonight]) != nil)
        let tooOld = (-15 ... -11).map { snapshot($0, sleep: 7.5) }
        #expect(shortNight(tooOld + [tonight]) == nil)
    }

    @Test func aGoalThatWasNeverUsedDoesNotHoldUpTheDay() {
        let day = build(input([snapshot(0, steps: 9000, mood: true)]))
        #expect(known(day).map(\.pillar) == [.movement, .mind])
        #expect(day.isCovered)
        #expect(day.next.headline == "Today is covered.")
        #expect(!build(input([])).isCovered)
    }

    @Test func aShortNightIsMeasuredAgainstYourOwnUsual() {
        let usual = (-6 ... -1).map { snapshot($0, sleep: 7.5) }
        func last(_ hours: Double) -> String? {
            shortNight(usual + [snapshot(0, sleep: hours)])
        }
        #expect(last(0) == nil)
        #expect(last(6.5) == "You slept 6 h 30 min, 1 h under your usual.")
        #expect(last(6.75) == "You slept 6 h 45 min, 45 min under your usual.")
        #expect(last(7) == nil)
        #expect(shortNight(usual.suffix(4) + [snapshot(0, sleep: 5)]) == nil)
        let unworn = [snapshot(-7, sleep: 0)] + usual + [snapshot(0, sleep: 6.5)]
        #expect(shortNight(unworn) == last(6.5), "A night without a reading is not a night without sleep")
        #expect(last(0) == nil)
    }

    @Test func strandLeavesTodayOutOfTheSentenceButOnTheChart() throws {
        let steps = (-6 ... -1).map { snapshot($0, steps: 8000) } + [snapshot(0, steps: 500)]
        let strand = PillarStrand.build(.movement, input: input(steps))
        #expect(strand.samples.count == 7)
        #expect(strand.samples.last?.isPartial == true)
        let sentence = try #require(strand.takeaway)
        #expect(sentence.hasPrefix("Steady"))
        #expect(strand.goal == 7000)
    }

    @Test func strandNamesItsSourceAndWhatIsMissing() {
        let meals = (-3 ... -1).map { snapshot($0, protein: 120) }
        let facts = PillarStrand.build(.food, input: input(meals)).facts
        #expect(facts.contains(.init(label: "Source", value: "Fitatu file")))
        #expect(facts.contains(.init(label: "Based on", value: "3 of the last 28 days")))
        #expect(facts.contains(.init(label: "Missing", value: "25 days, left out")))
    }

    @Test func foodGoalComesFromTheLastDayWithFood() {
        let days = [snapshot(-2, protein: 120), snapshot(-1, steps: 4000), snapshot(0, steps: 500)]
        #expect(PillarStrand.build(.food, input: input(days)).goal == 127.5)
        #expect(PillarStrand.build(.food, input: input([snapshot(-1, steps: 4000)])).goal == nil)
    }

    @Test(arguments: PillarKind.allCases)
    func emptyStrandsSayNothing(pillar: PillarKind) {
        let strand = PillarStrand.build(pillar, input: input([]))
        #expect(strand.samples.isEmpty)
        #expect(strand.takeaway == nil)
        #expect(!strand.facts.contains { $0.label == "Latest" })
    }
}
