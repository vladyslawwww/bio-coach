public import Foundation

public struct RecoveryReminderAction: Codable, Equatable, Sendable {
    public enum Destination: Codable, Equatable, Sendable {
        case dailyCheckIn
        case nutritionEvidence
        case recoveryPlan(UUID)
    }

    public let id: String
    public let title: String
    public let priority: Int
    public let usefulUntil: Date
    public let needsFollowUp: Bool
    public let followUpSent: Bool
    public let destination: Destination

    public init(
        id: String,
        title: String,
        priority: Int,
        usefulUntil: Date,
        needsFollowUp: Bool = false,
        followUpSent: Bool = false,
        destination: Destination = .dailyCheckIn
    ) throws {
        guard
            !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw DomainValidationError.emptyRecoveryReminderAction
        }
        self.id = id
        self.title = title
        self.priority = priority
        self.usefulUntil = usefulUntil
        self.needsFollowUp = needsFollowUp
        self.followUpSent = followUpSent
        self.destination = destination
    }
}

public struct RecoveryQuietHours: Codable, Equatable, Sendable {
    public let startHour: Int
    public let endHour: Int

    public init(startHour: Int, endHour: Int) {
        self.startHour = min(max(startHour, 0), 23)
        self.endHour = min(max(endHour, 0), 23)
    }

    func end(after date: Date, calendar: Calendar) -> Date? {
        guard startHour != endHour else { return nil }
        let hour = calendar.component(.hour, from: date)
        let isQuiet = startHour < endHour
            ? hour >= startHour && hour < endHour
            : hour >= startHour || hour < endHour
        guard isQuiet else { return date }
        let endDayOffset = startHour > endHour && hour >= startHour ? 1 : 0
        guard
            let day = calendar
                .date(byAdding: .day, value: endDayOffset, to: calendar.startOfDay(for: date))
        else {
            return nil
        }
        return calendar.date(byAdding: .hour, value: endHour, to: day)
    }
}

public struct RecoveryReminderSchedule: Equatable, Sendable {
    public let actionIDs: [String]
    public let fireDate: Date
    public let isFollowUp: Bool
}

public struct RecoveryReminderPreview: Equatable, Sendable {
    public let title = "Bio-Coach"
    public let body: String

    public init(actionCount: Int, discreet: Bool) {
        guard !discreet else {
            body = "You have a Bio-Coach reminder."
            return
        }
        body = actionCount == 1
            ? "One recovery action is ready on Today."
            : "\(actionCount) recovery actions are ready on Today."
    }
}

public enum RecoveryReminderPolicy {
    public static func schedule(
        actions: [RecoveryReminderAction],
        now: Date,
        quietHours: RecoveryQuietHours?,
        snoozedUntil: Date?,
        calendar: Calendar,
        followUp: Bool = false
    ) -> RecoveryReminderSchedule? {
        let ordered = actions
            .filter { $0.usefulUntil > now && (!followUp || ($0.needsFollowUp && !$0.followUpSent)) }
            .sorted { lhs, rhs in
                lhs.priority == rhs.priority ? lhs.id < rhs.id : lhs.priority < rhs.priority
            }
        guard !ordered.isEmpty else { return nil }
        var fireDate = max(now, snoozedUntil ?? now)
        if let quietHours, let opening = quietHours.end(after: fireDate, calendar: calendar) {
            fireDate = max(fireDate, opening)
        }
        let useful = ordered.filter { $0.usefulUntil > fireDate }
        guard !useful.isEmpty else { return nil }
        return RecoveryReminderSchedule(
            actionIDs: useful.map(\.id),
            fireDate: fireDate,
            isFollowUp: followUp
        )
    }
}
