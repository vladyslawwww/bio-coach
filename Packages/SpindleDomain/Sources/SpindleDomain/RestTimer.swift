public import Foundation

/// A rest interval measured against a deadline, so background time is included.
public struct RestTimer: Codable, Equatable, Sendable {
    public let duration: TimeInterval
    public let deadline: Date

    private init(duration: TimeInterval, deadline: Date) {
        self.duration = duration
        self.deadline = deadline
    }

    public static func started(duration: TimeInterval, at now: Date) -> Self {
        let duration = duration.isFinite ? max(0, duration) : 0
        return Self(duration: duration, deadline: now.addingTimeInterval(duration))
    }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, deadline.timeIntervalSince(now))
    }
}
