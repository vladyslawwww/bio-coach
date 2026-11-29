public import Foundation

/// Deadline-based rest timer state with deterministic clock injection.
public struct RestTimerState: Codable, Equatable, Sendable {
    public var deadline: Date?
    public var durationSeconds: Int

    public init(deadline: Date? = nil, durationSeconds: Int = 90) {
        self.deadline = deadline
        self.durationSeconds = max(1, durationSeconds)
    }

    public var isRunning: Bool {
        deadline != nil
    }

    public mutating func start(now: Date, durationSeconds: Int = 90) {
        let duration = max(1, durationSeconds)
        self.durationSeconds = duration
        deadline = now.addingTimeInterval(TimeInterval(duration))
    }

    public mutating func restart(now: Date) {
        deadline = now.addingTimeInterval(TimeInterval(durationSeconds))
    }

    public mutating func skip() {
        deadline = nil
    }

    public func remainingSeconds(now: Date) -> Int {
        guard let deadline else {
            return 0
        }
        return max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }

    public func isFinished(now: Date) -> Bool {
        guard let deadline else {
            return false
        }
        return now >= deadline
    }
}
