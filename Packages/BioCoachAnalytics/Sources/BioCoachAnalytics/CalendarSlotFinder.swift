public import Foundation

public struct CalendarSlotFinder: Sendable {
    public init() {}

    public func find(
        in window: DateInterval,
        busy: [DateInterval],
        duration: TimeInterval,
        buffer: TimeInterval,
        preferredStart: Date? = nil
    ) -> DateInterval? {
        guard duration > 0, buffer >= 0 else { return nil }
        let occupied = busy.sorted { $0.start < $1.start }
        func firstFit(
            _ length: TimeInterval,
            startingAt initialCursor: Date = window.start
        ) -> DateInterval? {
            var cursor = max(window.start, initialCursor)
            for event in occupied {
                let start = event.start.addingTimeInterval(-buffer)
                let end = event.end.addingTimeInterval(buffer)
                if cursor.addingTimeInterval(length) <= min(start, window.end) {
                    return DateInterval(start: cursor, duration: length)
                }
                cursor = max(cursor, end)
                if cursor >= window.end {
                    return nil
                }
            }
            guard cursor.addingTimeInterval(length) <= window.end else { return nil }
            return DateInterval(start: cursor, duration: length)
        }
        if let preferredStart, window.start <= preferredStart, preferredStart < window.end {
            if let preferred = firstFit(duration, startingAt: preferredStart) {
                return preferred
            }
            if duration > 900, let preferred = firstFit(900, startingAt: preferredStart) {
                return preferred
            }
        }
        return firstFit(duration) ?? (duration > 900 ? firstFit(900) : nil)
    }
}
