public import Foundation

/// A recurring cardio goal that remains a proposal until the user approves it.
public struct ConditioningGoal: Codable, Equatable, Sendable {
    public let sessionsPerWeek: Int
    public let durationMinutes: Int
    public let isApproved: Bool

    public init(sessionsPerWeek: Int, durationMinutes: Int, isApproved: Bool = false) throws {
        guard (1 ... 7).contains(sessionsPerWeek) else {
            throw DomainValidationError.outOfRange(
                field: "sessionsPerWeek",
                value: sessionsPerWeek,
                min: 1,
                max: 7
            )
        }
        guard (10 ... 120).contains(durationMinutes) else {
            throw DomainValidationError.outOfRange(
                field: "durationMinutes",
                value: durationMinutes,
                min: 10,
                max: 120
            )
        }
        self.sessionsPerWeek = sessionsPerWeek
        self.durationMinutes = durationMinutes
        self.isApproved = isApproved
    }

    public func approved() throws -> Self {
        try Self(sessionsPerWeek: sessionsPerWeek, durationMinutes: durationMinutes, isApproved: true)
    }
}

public enum ActivityPriorityWinner: String, Codable, Equatable, Sendable {
    case requestedActivity
    case plannedLift
}

public struct ActivityPriorityDecision: Codable, Equatable, Sendable {
    public let winner: ActivityPriorityWinner
    public let reason: String

    public init(requestedActivityPriority: Int, liftPriority: Int) {
        if requestedActivityPriority > liftPriority {
            winner = .requestedActivity
            reason = "The requested activity has higher priority; the lift change is recorded for undo."
        } else {
            winner = .plannedLift
            reason = "The lift ties or outranks the request; keep the activity on request."
        }
    }
}

/// Selects at most the requested number of conditioning blocks from explicit availability.
public enum ConditioningSchedulePlanner {
    public static func schedule(
        goal: ConditioningGoal,
        availability: [DateInterval],
        occupied: [DateInterval]
    ) -> [DateInterval] {
        guard goal.isApproved else { return [] }
        var scheduled: [DateInterval] = []
        let duration = TimeInterval(goal.durationMinutes * 60)

        for window in availability.sorted(by: { $0.start < $1.start })
            where scheduled.count < goal.sessionsPerWeek
        {
            var candidate = window.start
            let conflicts = (occupied + scheduled).sorted(by: { $0.start < $1.start })
            for conflict in conflicts where conflict.end > candidate && conflict.start < window.end {
                if candidate + duration <= conflict.start {
                    break
                }
                candidate = max(candidate, conflict.end)
            }
            if candidate + duration <= window.end {
                scheduled.append(DateInterval(start: candidate, duration: duration))
            }
        }
        return scheduled
    }
}
