public import Foundation
public import SpindleDomain

/// Connectivity and load status for the strength training screen.
public enum TrainingScreenMode: Equatable, Sendable {
    case live
    case offline
    case error
}

/// Saved workouts and gym settings, as the screens see them.
public struct TrainingSessionState: Equatable, Sendable {
    public var mode: TrainingScreenMode
    public var history: [WorkoutSession] = []
    public var isLoading = false
    public var isSaving = false
    public var gyms = GymSettings()

    public init(mode: TrainingScreenMode = .live) {
        self.mode = mode
    }

    public func gymROI(now: Date, calendar: Calendar = .current, currencyCode: String) -> GymMembershipROI {
        GymMembershipROI.from(
            sessions: history,
            monthlyFee: gyms.monthlyFee,
            currencyCode: currencyCode,
            period: calendar.dateInterval(of: .month, for: now) ?? DateInterval(start: now, duration: 86400)
        )
    }
}
