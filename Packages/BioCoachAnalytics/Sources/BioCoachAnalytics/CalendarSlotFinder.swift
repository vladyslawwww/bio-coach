public import Foundation

public struct CalendarSlotFinder: Sendable {
    public init() {}

    public func find(
        in window: DateInterval,
        busy: [DateInterval],
        duration: TimeInterval,
        buffer: TimeInterval
    ) -> DateInterval? {
        guard duration > 0, buffer >= 0 else { return nil }
        let occupied = busy.sorted { $0.start < $1.start }
        func firstFit(_ length: TimeInterval) -> DateInterval? {
            var cursor = window.start
            for event in occupied {
                let start = event.start.addingTimeInterval(-buffer)
                let end = event.end.addingTimeInterval(buffer)
                if cursor.addingTimeInterval(length) <= min(start, window.end) {
                    return DateInterval(start: cursor, duration: length)
                }
                cursor = max(cursor, end)
                switch cursor.compare(window.end) {
                case .orderedAscending:
                    break
                case .orderedSame, .orderedDescending:
                    return nil
                }
            }
            guard cursor.addingTimeInterval(length) <= window.end else { return nil }
            return DateInterval(start: cursor, duration: length)
        }
        return firstFit(duration) ?? (duration > 900 ? firstFit(900) : nil)
    }
}
