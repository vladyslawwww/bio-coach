import BioCoachDomain
import SwiftUI

extension MuscleGroup {
    var taper: Float {
        switch self {
        case .forearms, .calves, .backLats: 0.48
        case .quads, .hamstrings, .sideDelts, .frontDelts, .rearDelts: 0.28
        case .chest, .abs, .glutes: -0.12
        case .biceps, .triceps, .upperBack: 0.16
        }
    }

    var anatomyTint: UIColor {
        switch self {
        case .chest, .quads, .upperBack, .forearms: .systemTeal
        case .backLats, .frontDelts, .hamstrings, .abs: .systemBlue
        case .rearDelts, .biceps, .glutes, .calves: .systemMint
        case .sideDelts, .triceps: .systemIndigo
        }
    }
}
