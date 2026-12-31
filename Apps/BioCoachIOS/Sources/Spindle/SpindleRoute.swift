import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// A place reached by going deeper from the day.
enum SpindleRoute: Hashable {
    case strand(PillarKind)
    case training
    case coach
    case numbers
    case pastDays
    case everything
}

/// Something quick laid over the current place, then gone.
enum SpindleSheet: Hashable, Identifiable {
    case checkIn
    case body
    case food
    case water
    case caffeine
    case supplements
    case lifestyle
    case routine
    case routines
    case gyms
    case awards
    case settings
    case coachSettings
    case analytics(AnalyticsLens)

    var id: Self {
        self
    }
}

/// How any screen moves around the app without knowing where it sits.
struct SpindleNavigator {
    let open: @MainActor (SpindleRoute) -> Void
    let present: @MainActor (SpindleSheet) -> Void
    /// Opens Coach with a message ready to edit and send.
    let ask: @MainActor (String) -> Void
    let openSetup: @MainActor () -> Void
}
