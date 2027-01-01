import SwiftUI

extension EnvironmentValues {
    /// `nil` uses the fixed colours, which also have high-contrast versions.
    @Entry var spindleSky: SpindleSky?
}

/// A surface that follows the sky where there is one.
struct SpindleTone: ShapeStyle {
    private enum Role {
        case ground, raised, sunken, ink
    }

    private let role: Role

    static let ground = Self(role: .ground)
    static let raised = Self(role: .raised)
    static let sunken = Self(role: .sunken)
    /// For a control that is either ink or a surface.
    static let ink = Self(role: .ink)

    func resolve(in environment: EnvironmentValues) -> Color {
        let sky = environment.spindleSky
        return switch role {
        case .ground: sky?.base.color ?? Color("CanvasPrimary")
        case .raised: sky?.raised.color ?? Color("SurfaceCard")
        case .sunken: sky?.sunken.color ?? Color("SurfaceSunken")
        case .ink: SpindleColor.ink
        }
    }
}
