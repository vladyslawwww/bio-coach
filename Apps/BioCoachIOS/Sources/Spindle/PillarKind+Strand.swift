import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// What each pillar offers next.
extension PillarKind {
    var emptySentence: String {
        switch self {
        case .physique: "Log a meal and your protein shows up here."
        case .longevity: "Connect Apple Health and your steps show up here."
        case .strength: "Log one set and your training shows up here."
        case .consistency: "Log anything and your habits show up here."
        case .readiness: "Wear your watch to bed and your sleep shows up here."
        }
    }

    var lens: AnalyticsLens {
        switch self {
        case .physique: .nutrition
        case .strength: .training
        case .longevity, .consistency, .readiness: .recovery
        }
    }

    var strandActionTitle: String {
        switch self {
        case .physique: "Log food"
        case .longevity: "Log water"
        case .strength: "Start training"
        case .consistency: "See past days"
        case .readiness: "Check in"
        }
    }
}

@MainActor
extension SpindleNavigator {
    func act(on pillar: PillarKind) {
        switch pillar {
        case .physique: present(.food)
        case .longevity: present(.water)
        case .strength: open(.training)
        case .consistency: open(.pastDays)
        case .readiness: present(.checkIn)
        }
    }
}
