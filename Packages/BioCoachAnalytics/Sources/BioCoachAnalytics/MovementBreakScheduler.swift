public import Foundation

public struct MovementBreakSchedule: Equatable, Sendable {
    public let walk: DateInterval
    public let standing: DateInterval

    public init(walk: DateInterval, standing: DateInterval) {
        self.walk = walk
        self.standing = standing
    }
}

/// Places one walk and a separate standing break inside a configured work window.
public struct MovementBreakScheduler: Sendable {
    public init() {}

    public func schedule(
        in workHours: DateInterval,
        busy: [DateInterval],
        walkDuration: TimeInterval = 900,
        standingDuration: TimeInterval = 300,
        buffer: TimeInterval = 600
    ) -> MovementBreakSchedule? {
        guard walkDuration > 0, standingDuration > 0 else { return nil }
        let finder = CalendarSlotFinder()
        guard let walk = finder.find(
            in: workHours,
            busy: busy,
            duration: walkDuration,
            buffer: buffer
        ), let standing = finder.find(
            in: workHours,
            busy: busy + [walk],
            duration: standingDuration,
            buffer: buffer
        ) else { return nil }
        return MovementBreakSchedule(walk: walk, standing: standing)
    }
}
