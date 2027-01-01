import Foundation
import SpindleDomain

enum CardioMinutes {
    /// Minutes of cardio on each day. The same run can come from Spindle and from another app, so time
    /// covered
    /// twice counts once.
    static func byDayID(_ input: HistoricalAnalytics3DEngine.Input) -> [String: Int] {
        let logged = input.cardio.filter(\.isCardio).map {
            DateInterval(start: $0.startedAt, duration: Double($0.durationSeconds))
        }
        let imported = input.healthSnapshots.flatMap(\.importedActivities)
            .filter { $0.activityKind == .conditioning && !$0.isSpindleOwned }
            .map { DateInterval(start: $0.startedAt, duration: Double($0.durationMinutes) * 60) }
        var covered = Date.distantPast
        var seconds: [String: Double] = [:]
        for session in (logged + imported).sorted() where session.start <= input.referenceDate {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: session.start, calendar: input.calendar)
            seconds[dayID, default: 0] += max(0, session.end.timeIntervalSince(max(session.start, covered)))
            covered = max(covered, session.end)
        }
        return seconds.mapValues { Int($0 / 60) }
    }
}
