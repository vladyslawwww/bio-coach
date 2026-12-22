public import Foundation

/// Finds a consistent user logging time that could make an existing routine easier to follow.
public enum SupplementRoutineProposalDetector {
    public static func proposal(
        schedule: SupplementSchedule,
        logs: [SupplementIntakeLog],
        createdAt: Date,
        calendar: Calendar = .current
    ) throws -> SupplementChangeProposal? {
        let recentLogs = logs
            .filter { log in
                log.scheduleID == schedule.id
                    && log.loggedAt <= createdAt
                    && log.loggedAt >= createdAt.addingTimeInterval(-30 * 86400)
            }
            .sorted { $0.loggedAt < $1.loggedAt }
        let dailyLogs = Dictionary(grouping: recentLogs) { calendar.startOfDay(for: $0.loggedAt) }
            .values
            .compactMap(\.last)
        guard dailyLogs.count >= 3 else { return nil }

        let times = dailyLogs.map { minuteOfDay(for: $0.loggedAt, calendar: calendar) }.sorted()
        let typicalMinute = times[times.count / 2]
        let consistentLogs = dailyLogs.filter {
            abs(minuteOfDay(for: $0.loggedAt, calendar: calendar) - typicalMinute) <= 30
        }
        guard
            consistentLogs.count * 4 >= dailyLogs.count * 3,
            abs(typicalMinute - schedule.scheduledMinuteOfDay) >= 60 else { return nil }

        let proposedSchedule = try SupplementSchedule(
            id: schedule.id,
            name: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            scheduledMinuteOfDay: typicalMinute,
            cue: schedule.cue
        )
        let evidenceLogs = consistentLogs.sorted { $0.loggedAt < $1.loggedAt }
        let ids = evidenceLogs.map(\.id)
        let evidence = evidenceLogs.map { log in
            "\(log.id.uuidString) at \(Self.timestamp(log.loggedAt))"
        }.joined(separator: "; ")
        return try SupplementChangeProposal(
            id: evidenceLogs[evidenceLogs.count - 1].id,
            currentScheduleID: schedule.id,
            proposedSchedule: proposedSchedule,
            reason: "Your recent logs suggest this routine may fit better at \(Self.time(typicalMinute)).",
            evidence: "\(evidenceLogs.count) logged entries at a consistent time: \(evidence).",
            evidenceLogIDs: ids,
            uncertainty: "Logs show when you recorded the routine, not why. This is a timing suggestion. "
                + "Keep your current routine unless you approve it.",
            createdAt: createdAt
        )
    }

    private static func minuteOfDay(for date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func time(_ minute: Int) -> String {
        let hour = minute / 60
        let minutes = minute % 60
        return String(format: "%02d:%02d", hour, minutes)
    }

    private static func timestamp(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
