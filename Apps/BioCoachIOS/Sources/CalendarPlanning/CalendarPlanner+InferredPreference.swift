import BioCoachPersistence
import Foundation

extension CalendarPlanner {
    func preferredStart(in window: DateInterval) async throws -> Date? {
        let snapshot = try await preferenceRepository.fetch()
        guard let minute = snapshot.preferredMinuteOfDay else { return nil }
        var components = Calendar.current.dateComponents([.year, .month, .day], from: window.start)
        components.hour = minute / 60
        components.minute = minute % 60
        guard
            let date = Calendar.current.date(from: components),
            window.start <= date, date < window.end else { return nil }
        return date
    }
}
