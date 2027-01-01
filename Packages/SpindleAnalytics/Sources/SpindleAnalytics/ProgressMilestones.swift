import Foundation
import SpindleDomain

public struct ProgressMilestones: Equatable, Sendable {
    public struct Track: Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let count: Int
        fileprivate let periods: [Int: Int]
        /// Days, or weeks, with at least one paused day.
        fileprivate let paused: Set<Int>

        public let weekly: Bool

        public func streak(workoutDaysPerWeek: Int? = nil) -> Streak {
            let target = id == "training" ? max(1, min(7, workoutDaysPerWeek ?? 1)) : 1
            return Streak(periods: periods, paused: paused, target: target)
        }

        fileprivate init(
            _ id: String,
            _ title: String,
            days: Set<Date>,
            input: HistoricalAnalytics3DEngine.Input
        ) {
            self.id = id
            self.title = title
            count = days.count
            let calendar = input.calendar
            weekly = id == "training" || id == "body"
            let unit: Calendar.Component = weekly ? .weekOfYear : .day
            let today = input.referenceDate
            let anchor = calendar.dateInterval(of: unit, for: today)?.start ?? calendar.startOfDay(for: today)
            let daysPerPeriod = weekly ? 7 : 1
            func period(of day: Date) -> Int? {
                guard let start = calendar.dateInterval(of: unit, for: day)?.start else { return nil }
                return calendar.dateComponents([.day], from: start, to: anchor).day.map { $0 / daysPerPeriod }
            }
            periods = days.compactMap(period).reduce(into: [:]) { $0[$1, default: 0] += 1 }
            let pauses = input.wellnessSnapshot.routinePauses ?? []
            paused = pauses.reduce(into: []) { offsets, pause in
                guard
                    let newest = period(of: min(pause.lastDay, today)),
                    let oldest = period(of: pause.firstDay), newest <= oldest
                else { return }
                offsets.formUnion(newest ... oldest)
            }
        }

        public var earned: [Int] {
            Self.thresholds.filter { count >= $0 }
        }

        public var next: Int? {
            Self.thresholds.first { count < $0 }
        }

        public var remainingDays: Int? {
            next.map { $0 - count }
        }

        public var tierFraction: Double {
            guard let next else { return 1 }
            let start = earned.last ?? 0
            return Double(count - start) / Double(next - start)
        }

        public static let thresholds = [1, 5, 10, 25, 50, 100, 250, 500, 1000]
    }

    public let tracks: [Track]
    public let trainingDaysThisWeek: Int

    public init(input: HistoricalAnalytics3DEngine.Input) {
        let trainingDates = input.workouts.filter { $0.sets.contains { !$0.isWarmup } }.map(\.startedAt)
        let trainingDays = Self.days(trainingDates, input: input)
        let healthDays = input.healthSnapshots.filter { $0.mood != nil }.map(\.day)
        let nutritionDays = input.healthSnapshots.filter {
            $0.nutrition?.reportedFields.contains(.calories) == true
        }.map(\.day)
        let bodyDates = input.measurements.checkIns.filter { checkIn in
            !checkIn.progressPhotoIDs.isEmpty || checkIn.readings.contains { $0.source == .manualEntry }
        }.map(\.scheduledAt)
        let hydration = input.wellnessSnapshot.waterLogs.map(\.loggedAt)
        let supplements = input.wellnessSnapshot.supplementLogs.map(\.loggedAt)
        func track(_ id: String, _ title: String, _ dates: [Date]) -> Track {
            Track(id, title, days: Self.days(dates, input: input), input: input)
        }
        tracks = [
            Track("training", "Strength training days", days: trainingDays, input: input),
            track("hydration", "Hydration log days", hydration),
            track("supplements", "Supplement log days", supplements),
            track("health", "Health check-in days", healthDays),
            track("nutrition", "Food log days", nutritionDays),
            track("body", "Body check-in days", bodyDates),
        ]
        let week = input.calendar.dateInterval(of: .weekOfYear, for: input.referenceDate)
        trainingDaysThisWeek = trainingDays.count { day in week?.contains(day) == true }
    }

    private static func days(_ dates: [Date], input: HistoricalAnalytics3DEngine.Input) -> Set<Date> {
        Set(dates.lazy.filter { $0 <= input.referenceDate }.map { input.calendar.startOfDay(for: $0) })
    }
}

public extension ProgressMilestones {
    struct Streak: Equatable, Sendable {
        public let current: Int
        public let best: Int
        public let isProtected: Bool
        /// Oldest first, ending with the open day or week.
        public let recent: [Bool]
        public let target: Int

        fileprivate init(periods: [Int: Int], paused: Set<Int>, target: Int) {
            self.target = target
            let hits = periods.filter { $0.value >= target }.keys.sorted(by: >)
            recent = (0 ... 6).reversed().map { periods[$0, default: 0] >= target }
            func missed(between newer: Int, and older: Int) -> Int {
                older - newer - 1 - paused.count { $0 > newer && $0 < older }
            }
            var run = 0
            var longest = 0
            var previous: Int?
            for offset in hits {
                // A single gap preserves the run without adding unearned credit.
                if let previous, missed(between: offset, and: previous) > 1 {
                    run = 0
                }
                run += 1
                longest = max(longest, run)
                previous = offset
            }
            best = longest
            let missedSince = previous.map { missed(between: 0, and: $0) } ?? 0
            current = missedSince <= 1 ? run : 0
            isProtected = missedSince == 1
        }
    }
}
