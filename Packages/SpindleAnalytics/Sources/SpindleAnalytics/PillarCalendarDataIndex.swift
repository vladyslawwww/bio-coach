import Foundation
import SpindleDomain

struct PillarProtectionContext {
    let day: Date
    let isToday: Bool
    let isPaused: Bool
    let index: PillarCalendarDataIndex
    let thresholds: PillarGoalThresholds
}

struct PillarCalendarDataIndex {
    let calendar: Calendar
    let snapshotsByDayID: [String: DailyHealthSnapshot]
    let workingSetsByDayID: [String: Int]
    let waterMlByDayID: [String: Int]
    let waterGoalMl: Int
    let cardioMinutesByDayID: [String: Int]
    let proteinDays: Set<Date>
    let calorieDays: Set<Date>
    let waterDays: Set<Date>
    let checkInDays: Set<Date>
    private let today: Date
    private let trainingSets: [Date: Int]

    var trainingDays: Set<Date> {
        Set(trainingSets.keys)
    }

    let routinePauses: [RoutinePause]

    init(input: HistoricalAnalytics3DEngine.Input) {
        let cal = input.calendar
        calendar = cal
        today = cal.startOfDay(for: input.referenceDate)
        snapshotsByDayID = Dictionary(
            input.healthSnapshots.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let activeWorkouts = Self.activeWorkouts(
            from: input.workouts,
            referenceDate: input.referenceDate,
            calendar: cal
        )
        workingSetsByDayID = activeWorkouts.reduce(into: [:]) {
            $0[$1.dayID, default: 0] += $1.workingSets
        }
        trainingSets = activeWorkouts.reduce(into: [:]) { $0[$1.dayStart, default: 0] += $1.workingSets }
        waterMlByDayID = input.wellnessSnapshot.waterLogs.reduce(into: [:]) { counts, log in
            let dayID = DailyHealthSnapshot.dayIdentifier(for: log.loggedAt, calendar: cal)
            counts[dayID, default: 0] += log.effectiveHydrationMillilitres
        }
        waterGoalMl = max(
            1,
            input.wellnessSnapshot.waterRoutine.dailyGoalMillilitres
        )
        cardioMinutesByDayID = Self.cardioMinutes(input)
        func days(where holds: (DailyHealthSnapshot) -> Bool) -> Set<Date> {
            Set(input.healthSnapshots.filter(holds).map { cal.startOfDay(for: $0.day) })
        }
        proteinDays = days {
            $0.nutrition.map { $0.reportedFields.contains(.protein) && $0.proteinGrams > 0 } ?? false
        }
        calorieDays = days {
            $0.nutrition.map { $0.reportedFields.contains(.calories) && $0.caloriesKcal > 0 } ?? false
        }
        checkInDays = days { $0.mood != nil }
        waterDays = Set(input.wellnessSnapshot.waterLogs.map { cal.startOfDay(for: $0.loggedAt) })
        routinePauses = input.wellnessSnapshot.routinePauses
    }

    /// A past day without any food or water logged says nothing. Today is still open.
    func isFoodUnknown(on day: Date, dayID: String) -> Bool {
        let start = calendar.startOfDay(for: day)
        return start < today && !waterDays.contains(start) && !proteinDays.contains(start)
            && !calorieDays.contains(start)
    }

    func hydrationRatio(for dayID: String) -> Double {
        Double(waterMlByDayID[dayID, default: 0]) / Double(waterGoalMl)
    }

    /// Days of that week with a full session, up to and including `day`.
    func weeklyTrainingDays(containing day: Date, minimumSets: Int) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: day) else { return 0 }
        return trainingSets.count { $0.key >= week.start && $0.key <= day && $0.value >= minimumSets }
    }

    /// Days of that week with a check-in, up to and including `day`.
    func weeklyCheckInDays(containing day: Date) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: day) else { return 0 }
        return checkInDays.count { $0 >= week.start && $0 <= day }
    }

    /// Sessions logged in Spindle come back from Apple Health too, so those copies are left out.
    private static func cardioMinutes(_ input: HistoricalAnalytics3DEngine.Input) -> [String: Int] {
        let logged = input.cardio.map { ($0.startedAt, $0.durationSeconds / 60) }
        let imported = input.healthSnapshots.flatMap(\.importedActivities)
            .filter { $0.activityKind == .conditioning && !$0.isSpindleOwned }
            .map { ($0.startedAt, $0.durationMinutes) }
        return (logged + imported).filter { $0.0 <= input.referenceDate }.reduce(into: [:]) {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: $1.0, calendar: input.calendar)
            $0[dayID, default: 0] += $1.1
        }
    }

    /// Whether the user has logged this at all in the four weeks up to `day`.
    func isTracked(_ logged: Set<Date>, on day: Date) -> Bool {
        let last = calendar.startOfDay(for: day)
        guard let first = calendar.date(byAdding: .day, value: 1 - SpindleDay.knownWindowDays, to: last)
        else { return false }
        return logged.contains { $0 >= first && $0 <= last }
    }

    /// How far this night began from the middle of the two weeks before it, once five of those are known.
    func hoursFromUsualBedtime(on day: Date, dayID: String) -> Double? {
        func bedtime(_ dayID: String) -> Double? {
            snapshotsByDayID[dayID]?.sleep.map(\.bedtimeHour24).flatMap { hour in
                // Counted from noon, so 23:30 and 00:30 are an hour apart.
                hour.isFinite ? (hour + 12).truncatingRemainder(dividingBy: 24) : nil
            }
        }
        let earlier = (1 ... 14).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: day)
                .flatMap { bedtime(DailyHealthSnapshot.dayIdentifier(for: $0, calendar: calendar)) }
        }.sorted()
        guard let tonight = bedtime(dayID), earlier.count >= 5 else { return nil }
        let middle = earlier.count / 2
        let usual = earlier.count.isMultiple(of: 2)
            ? (earlier[middle - 1] + earlier[middle]) / 2 : earlier[middle]
        let apart = abs(tonight - usual)
        return min(apart, 24 - apart)
    }

    func isPaused(on day: Date) -> Bool {
        routinePauses.contains { $0.covers(day, calendar: calendar) }
    }

    private struct ActiveWorkoutDay {
        let dayID: String
        let dayStart: Date
        let workingSets: Int
    }

    private static func activeWorkouts(
        from workouts: [WorkoutSession],
        referenceDate: Date,
        calendar: Calendar
    ) -> [ActiveWorkoutDay] {
        workouts.compactMap { workout -> ActiveWorkoutDay? in
            let working = workout.sets.count { !$0.isWarmup }
            guard working > 0, workout.startedAt <= referenceDate else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: workout.startedAt, calendar: calendar)
            return ActiveWorkoutDay(
                dayID: dayID,
                dayStart: calendar.startOfDay(for: workout.startedAt),
                workingSets: working
            )
        }
    }
}
