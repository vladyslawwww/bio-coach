import BioCoachDomain
import BioCoachSync
import Foundation

/// Pure formatting and calm status copy helpers for calendar planning UI.
enum CalendarPlanFormatter {
    static func formatInterval(startDate: Date, endDate: Date, timeZoneIdentifier: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .gmt
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
    }

    static func formatSlotSummary(_ block: PlannedActivityBlock, timeZoneIdentifier: String) -> String {
        let range = formatInterval(
            startDate: block.startDate,
            endDate: block.endDate,
            timeZoneIdentifier: timeZoneIdentifier
        )
        return "\(range) (\(block.durationMinutes) min)"
    }

    static func label(for kind: PlannedActivityKind) -> String {
        switch kind {
        case .gym:
            "Gym Session"
        case .walk:
            "Walk"
        case .minimumViableSession:
            "15-min MVS"
        }
    }

    static func bannerText(
        feedbackMessage: String?,
        isOfflineMode: Bool,
        phase: CalendarSyncPhase,
        dayPlan: CalendarDayPlanResult?
    ) -> String? {
        if let feedbackMessage {
            return feedbackMessage
        }
        if isOfflineMode {
            return "Offline mode. Plan timed blocks locally without external calendar sync."
        }
        return phaseBanner(phase: phase, dayPlan: dayPlan)
    }

    private static func phaseBanner(
        phase: CalendarSyncPhase,
        dayPlan: CalendarDayPlanResult?
    ) -> String? {
        switch phase {
        case .needsPermission:
            "Connect your calendar to find gym and walk windows around your meetings."
        case .denied:
            "Calendar access is turned off. You can still plan blocks manually below."
        case .restricted:
            "Calendar access is restricted on this device. Manual planning remains available."
        case .emptyCalendars:
            "No calendars found yet. Add a manual block below whenever you are ready."
        case let .error(message):
            "Calendar sync paused (\(message)). Tap Retry or plan manually below."
        case .ready:
            readyRecommendationBanner(dayPlan: dayPlan)
        }
    }

    private static func readyRecommendationBanner(dayPlan: CalendarDayPlanResult?) -> String? {
        guard let gym = dayPlan?.gymRecommendation else {
            return nil
        }
        switch gym {
        case .slot:
            return nil
        case let .mvsFallback(_, explanation):
            return explanation
        case let .noFit(reason):
            return reason
        }
    }
}
