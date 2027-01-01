import SpindleDomain
import SwiftUI

extension SpindleSky {
    /// The sky someone sees at `date`. `minute` replaces the time of day.
    init(
        at date: Date, calendar: Calendar, look: SkyLook, isSystemDark: Bool = false, minute: Double? = nil
    ) {
        let sun = Daylight(on: date, calendar: calendar)
        self.init(
            minute: minute ?? Daylight.minute(of: date, calendar: calendar),
            sunrise: sun.sunrise,
            sunset: sun.sunset,
            keepingDark: look.keepsDark(isSystemDark: isSystemDark)
        )
    }
}

extension NextAction {
    /// Both lists have the same names, which a test checks.
    var scene: SpindleScene {
        SpindleScene(rawValue: rawValue) ?? .rest
    }
}

extension PillarKind {
    /// Its place among the five dyes.
    var order: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

/// Takes the space that is left and draws the scene there, with the sky running up behind the words above.
struct GlanceScene: View {
    let action: NextAction
    let sky: SpindleSky
    var isStill = true
    /// How far the scene reaches past the margins.
    var margin: CGFloat = 24
    /// Zero when something stands below it.
    var below: CGFloat = 24

    private static let above: CGFloat = 300

    var body: some View {
        Color.clear
            .background {
                SpindleSceneView(scene: action.scene, sky: sky, isStill: isStill, above: Self.above)
                    .padding(.top, -Self.above)
                    .padding(.horizontal, -margin)
                    .padding(.bottom, -below)
            }
            .allowsHitTesting(false)
            .zIndex(-1)
    }
}
