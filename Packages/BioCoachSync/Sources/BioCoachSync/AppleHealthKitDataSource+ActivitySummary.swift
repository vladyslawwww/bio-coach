#if canImport(HealthKit) && os(iOS)
    public import Foundation
    import HealthKit

    public struct HealthKitCoachActivityDay: Encodable, Sendable {
        public let year: Int?
        public let month: Int?
        public let day: Int?
        public let values: [String: Double]

        init(_ summary: HKActivitySummary, calendar: Calendar) {
            let date = summary.dateComponents(for: calendar)
            year = date.year
            month = date.month
            day = date.day
            values = [
                "active_kcal": summary.activeEnergyBurned.doubleValue(for: .kilocalorie()),
                "active_kcal_goal": summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie()),
                "move_minutes": summary.appleMoveTime.doubleValue(for: .minute()),
                "move_minutes_goal": summary.appleMoveTimeGoal.doubleValue(for: .minute()),
                "exercise_minutes": summary.appleExerciseTime.doubleValue(for: .minute()),
                "exercise_minutes_goal": summary.exerciseTimeGoal?.doubleValue(for: .minute()),
                "stand_hours": summary.appleStandHours.doubleValue(for: .count()),
                "stand_hours_goal": summary.standHoursGoal?.doubleValue(for: .count()),
                "move_mode": Double(summary.activityMoveMode.rawValue),
                "rings_paused": summary.isPaused ? 1 : 0,
            ].compactMapValues { $0 }.filter(\.value.isFinite)
        }
    }

    public extension AppleHealthKitDataSource {
        static var coachActivitySummaryIdentifier: String {
            HKObjectType.activitySummaryType().identifier
        }

        func fetchCoachActivitySummary(
            from start: Date,
            to end: Date,
            limit: Int
        ) async throws -> (days: [HealthKitCoachActivityDay], hasMore: Bool) {
            guard
                let store = (backend as? LiveHealthKitBackend)?.healthStore,
                start < end, (1 ... 100).contains(limit)
            else { throw HealthSyncError.queryFailed("Invalid Apple Health activity summary request.") }
            // Activity summaries use inclusive calendar days rather than sample timestamps.
            let parts: Set<Calendar.Component> = [.calendar, .era, .year, .month, .day]
            let startDay = calendar.dateComponents(parts, from: start)
            let endDay = calendar.dateComponents(parts, from: end.addingTimeInterval(-0.001))
            let predicate = HKQuery.predicate(
                forActivitySummariesBetweenStart: startDay, end: endDay
            )
            let result = try await HKActivitySummaryQueryDescriptor(predicate: predicate).result(for: store)
            let recent = result.sorted {
                let left = calendar.date(from: $0.dateComponents(for: calendar)) ?? .distantPast
                let right = calendar.date(from: $1.dateComponents(for: calendar)) ?? .distantPast
                return left > right
            }
            return (
                recent.prefix(limit).map { HealthKitCoachActivityDay($0, calendar: calendar) },
                result.count > limit
            )
        }
    }
#endif
