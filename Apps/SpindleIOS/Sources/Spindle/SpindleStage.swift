import SpindleDomain
import SwiftUI

/// The scene of the next action. It leaves a gap for itself and draws the sky behind the words above it.
struct SpindleStage: View {
    let action: NextAction
    let skyAbove: CGFloat
    /// False while a sheet or another screen covers the day.
    let isInFront: Bool
    @Environment(\.spindleSky) private var sky
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @State private var isOnScreen = true

    private static let height: CGFloat = 180

    var body: some View {
        // Increase Contrast has no sky, so it gets no scene either.
        if let sky {
            Color.clear
                .frame(height: Self.height)
                .background(alignment: .bottom) {
                    SpindleSceneView(
                        scene: action.scene,
                        sky: sky,
                        isStill: sensorySafe || !isInFront || !isOnScreen,
                        above: skyAbove
                    )
                    .frame(height: Self.height + skyAbove)
                    .background(alignment: .top) {
                        // Large text pushes the scene further down than the sky it draws.
                        sky.top.color.frame(height: 1200).alignmentGuide(.top) { $0[.bottom] - 1 }
                    }
                    .containerRelativeFrame(.horizontal)
                }
                .allowsHitTesting(false)
                .onScrollVisibilityChange(threshold: 0.01) { isOnScreen = $0 }
                // Last, so the words above stay in front of the sky.
                .zIndex(-1)
        }
    }
}

extension NextAction {
    /// What the main button does when no step of the list is due.
    var buttonTitle: String? {
        switch self {
        case .eat: "Log food"
        case .walk: "See your steps"
        case .train: "Start training"
        case .checkIn: "Check in"
        case .drink: "Log water"
        case .weighIn, .windDown, .rest, .covered: nil
        }
    }
}

@MainActor
extension SpindleNavigator {
    func start(_ action: NextAction) {
        switch action {
        case .eat: present(.food)
        case .walk: open(.strand(.movement))
        case .train: open(.training)
        case .checkIn: present(.checkIn)
        case .drink: present(.water)
        case .weighIn, .windDown, .rest, .covered: break
        }
    }
}
