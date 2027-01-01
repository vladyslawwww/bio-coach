public import Foundation

public struct MovementBreakSchedule: Equatable, Sendable {
    public let walk: DateInterval
    public let standing: DateInterval

    public init(walk: DateInterval, standing: DateInterval) {
        self.walk = walk
        self.standing = standing
    }
}

/// Places a 15-minute walk and a separate 5-minute standing break, each 10 minutes away from anything else.
public enum MovementBreakScheduler {
    public static func schedule(in workHours: DateInterval, busy: [DateInterval]) -> MovementBreakSchedule? {
        let finder = CalendarSlotFinder()
        guard
            let walk = finder.find(in: workHours, busy: busy, duration: 900, buffer: 600),
            let standing = finder.find(in: workHours, busy: busy + [walk], duration: 300, buffer: 600)
        else { return nil }
        return MovementBreakSchedule(walk: walk, standing: standing)
    }
}
