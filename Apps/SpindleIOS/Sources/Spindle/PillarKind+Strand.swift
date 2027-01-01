import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// What each pillar offers next.
extension PillarKind {
    var emptySentence: String {
        switch self {
        case .food: "Log a meal and your protein shows up here."
        case .movement: "Connect Apple Health and your steps show up here."
        case .strength: "Log one set and your training shows up here."
        case .mind: "Check in once and your energy shows up here."
        case .sleep: "Wear your watch to bed and your sleep shows up here."
        }
    }

    var lens: AnalyticsLens {
        switch self {
        case .food: .nutrition
        case .strength: .training
        case .movement, .mind, .sleep: .recovery
        }
    }

    var strandActionTitle: String {
        switch self {
        case .food: "Log food"
        case .movement: "See all your numbers"
        case .strength: "Start training"
        case .mind: "Check in"
        case .sleep: "See past days"
        }
    }
}

@MainActor
extension SpindleNavigator {
    func act(on pillar: PillarKind) {
        switch pillar {
        case .food: present(.food)
        case .movement: open(.numbers)
        case .strength: open(.training)
        case .mind: present(.checkIn)
        case .sleep: open(.pastDays)
        }
    }
}
