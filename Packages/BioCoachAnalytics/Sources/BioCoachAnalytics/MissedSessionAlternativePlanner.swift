public import BioCoachDomain
public import Foundation

public struct MissedSessionAlternative: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case shorter
        case later
        case rest
    }

    public let kind: Kind
    public let startDate: Date?
    public let endDate: Date?
    public let reason: String

    public var id: Kind {
        kind
    }

    public var durationMinutes: Int? {
        guard let startDate, let endDate else { return nil }
        return Int(endDate.timeIntervalSince(startDate) / 60)
    }

    fileprivate init(kind: Kind, slot: DateInterval? = nil, reason: String) {
        self.kind = kind
        startDate = slot?.start
        endDate = slot?.end
        self.reason = reason
    }
}

/// Builds provider-independent recovery choices from saved plans and user-supplied availability.
public struct MissedSessionAlternativePlanner: Sendable {
    private let slotFinder = CalendarSlotFinder()

    public init() {}

    public func alternatives(
        for missedPlan: PlannedActivityBlock,
        in availability: DateInterval,
        busy: [DateInterval],
        now: Date,
        recordedWorkouts: [WorkoutSession] = []
    ) -> [MissedSessionAlternative] {
        guard
            missedPlan.activityKind != .walk,
            missedPlan.endDate <= now,
            availability.end > availability.start
        else { return [] }
        let hasRecordedOutcome = recordedWorkouts.contains {
            $0.startedAt >= missedPlan.startDate && $0.startedAt < missedPlan.endDate
        }
        guard !hasRecordedOutcome else { return [] }
        let start = max(max(availability.start, now), missedPlan.endDate)
        guard start < availability.end else {
            return [
                rest(reason: "No saved session fits the availability you selected; rest remains available."),
            ]
        }
        let window = DateInterval(start: start, end: availability.end)
        let fullDuration = missedPlan.endDate.timeIntervalSince(missedPlan.startDate)
        var results: [MissedSessionAlternative] = []

        if
            fullDuration > 900,
            let slot = slotFinder.find(in: window, busy: busy, duration: 900, buffer: 600)
        {
            results.append(MissedSessionAlternative(
                kind: .shorter,
                slot: slot,
                reason: "A saved 15-minute session fits the availability you selected."
            ))
        }

        if
            let slot = slotFinder.find(in: window, busy: busy, duration: fullDuration, buffer: 600),
            slot.duration == fullDuration
        {
            results.append(MissedSessionAlternative(
                kind: .later,
                slot: slot,
                reason: "Your saved session fits later in the availability you selected."
            ))
        }

        results.append(rest(reason: results.isEmpty
                ? "No saved session fits the availability you selected; rest remains available."
                : "Rest remains available if you prefer."))
        return results
    }

    private func rest(reason: String) -> MissedSessionAlternative {
        MissedSessionAlternative(kind: .rest, reason: reason)
    }
}
