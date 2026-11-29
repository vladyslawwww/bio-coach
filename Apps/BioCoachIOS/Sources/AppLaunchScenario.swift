import BioCoachAnalytics
import BioCoachDomain
import Foundation

/// Deterministic launch scenarios enabling UAT reviewer agents to inject fixtures at the
/// production entry point via `--biocoach-scenario <id>` in DEBUG builds.
enum AppLaunchScenario: String, CaseIterable, Sendable {
    case empty
    case populated
    case lateBedtimeAlert
    case adhdLowEnergy
    case offline
    case error
    case calendarEmpty
    case calendarDenied
    case calendarRestricted
    case calendarEmptyCalendars
    case calendarPopulated
    case calendarJammed
    case calendarNoFit
    case calendarOffline
    case calendarError

    /// Returns the explicitly requested DEBUG launch scenario, or `nil` on normal launches and Release
    /// builds.
    static func explicitScenario(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self? {
        #if DEBUG
            guard
                let flagIdx = arguments.firstIndex(of: "--biocoach-scenario"),
                arguments.indices.contains(flagIdx + 1)
            else {
                return nil
            }
            return Self(rawValue: arguments[flagIdx + 1])
        #else
            return nil
        #endif
    }

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
        explicitScenario(arguments: arguments) ?? .empty
    }

    var isCalendarScenario: Bool {
        switch self {
        case .calendarEmpty,
             .calendarDenied,
             .calendarRestricted,
             .calendarEmptyCalendars,
             .calendarPopulated,
             .calendarJammed,
             .calendarNoFit,
             .calendarOffline,
             .calendarError:
            true
        case .empty, .populated, .lateBedtimeAlert, .adhdLowEnergy, .offline, .error:
            false
        }
    }

    var bannerMessage: String? {
        switch self {
        case .empty, .populated, .calendarPopulated:
            nil
        case .lateBedtimeAlert:
            "Bedtime after 23:00 raises next-day skip risk. Try a 22:15 wind-down."
        case .adhdLowEnergy:
            "Low energy day. Protect momentum with a 15-min Minimum Viable Session."
        case .offline:
            "Offline mode active. Deterministic scores and logging work without AI."
        case .error:
            "HealthKit sync paused. Tap Retry to refresh local snapshots."
        case .calendarEmpty:
            "Connect your calendar to find gym and walk windows around your meetings."
        case .calendarDenied:
            "Calendar access is turned off. You can still plan blocks manually offline."
        case .calendarRestricted:
            "Calendar access is restricted on this device. Manual planning remains available."
        case .calendarEmptyCalendars:
            "No calendars found yet. Add a manual block below whenever you are ready."
        case .calendarJammed:
            "Packed schedule today. A 15-min Minimum Viable Session still fits."
        case .calendarNoFit:
            "No open window before wind-down today. Plan manually if your day opens up."
        case .calendarOffline:
            "Offline mode. Plan timed blocks locally without external calendar sync."
        case .calendarError:
            "Calendar sync paused. Tap Retry or add a manual plan below."
        }
    }

    var initialSnapshots: [DailyHealthSnapshot] {
        switch self {
        case .empty,
             .error,
             .calendarEmpty,
             .calendarDenied,
             .calendarRestricted,
             .calendarEmptyCalendars,
             .calendarError:
            []
        case .populated,
             .lateBedtimeAlert,
             .adhdLowEnergy,
             .offline,
             .calendarPopulated,
             .calendarJammed,
             .calendarNoFit,
             .calendarOffline:
            [Self.sampleSnapshot(lowEnergy: self == .adhdLowEnergy)]
        }
    }

    private static func sampleSnapshot(lowEnergy: Bool) -> DailyHealthSnapshot {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        return DailyHealthSnapshot(
            id: "2026-11-28",
            day: day,
            steps: lowEnergy ? 4200 : 9200,
            activeEnergyKcal: lowEnergy ? 280 : 590,
            sleep: SleepRecord(durationHours: lowEnergy ? 5.8 : 7.8, bedtimeHour24: lowEnergy ? 24.0 : 22.4),
            nutrition: DailyNutrition(
                caloriesKcal: 2350,
                proteinGrams: 168,
                carbsGrams: 245,
                fatGrams: 72,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170
            ),
            mood: MoodCheckIn(
                moodScore: lowEnergy ? 2 : 4,
                energyScore: lowEnergy ? 2 : 4,
                stressScore: lowEnergy ? 4 : 2
            )
        )
    }
}
