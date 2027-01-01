import SpindleDomain
import SwiftUI

/// The scene of the next action. It leaves a gap for itself and draws the sky behind the words above it.
struct SpindleStage: View {
    let action: NextAction
    let skyAbove: CGFloat
    @Environment(\.spindleSky) private var sky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @Environment(\.scenePhase) private var phase
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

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
                        isStill: reduceMotion || sensorySafe || savesPower || phase != .active,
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
                .zIndex(-1)
                .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                    .receive(on: RunLoop.main)
                ) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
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
        case .weighIn, .drink, .windDown, .rest, .covered: nil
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
        case .weighIn, .drink, .windDown, .rest, .covered: break
        }
    }
}
