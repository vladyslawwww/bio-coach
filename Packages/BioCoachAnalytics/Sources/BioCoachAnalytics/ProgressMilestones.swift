import BioCoachDomain
import Foundation

public struct ProgressMilestones: Equatable, Sendable {
    public struct Track: Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let count: Int

        public var earned: [Int] {
            Self.thresholds.filter { count >= $0 }
        }

        public var next: Int? {
            Self.thresholds.first { count < $0 }
        }

        private static let thresholds = [1, 5, 10, 25, 50, 100, 250, 500, 1000]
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
        tracks = [
            Track(id: "training", title: "Strength training days", count: trainingDays.count),
            Track(id: "hydration", title: "Hydration log days", count: Self.days(
                input.wellnessSnapshot.waterLogs.map(\.loggedAt), input: input
            ).count),
            Track(id: "supplements", title: "Supplement log days", count: Self.days(
                input.wellnessSnapshot.supplementLogs.map(\.loggedAt), input: input
            ).count),
            Track(
                id: "health",
                title: "Health check-in days",
                count: Self.days(healthDays, input: input).count
            ),
            Track(
                id: "nutrition",
                title: "Food log days",
                count: Self.days(nutritionDays, input: input).count
            ),
            Track(id: "body", title: "Body check-in days", count: Self.days(bodyDates, input: input).count),
        ]
        let week = input.calendar.dateInterval(of: .weekOfYear, for: input.referenceDate)
        trainingDaysThisWeek = trainingDays.count { day in week?.contains(day) == true }
    }

    private static func days(_ dates: [Date], input: HistoricalAnalytics3DEngine.Input) -> Set<Date> {
        Set(dates.lazy.filter { $0 <= input.referenceDate }.map { input.calendar.startOfDay(for: $0) })
    }
}
