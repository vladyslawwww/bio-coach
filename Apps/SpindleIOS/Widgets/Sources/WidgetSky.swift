import SpindleDomain
import SwiftUI
import WidgetKit

extension View {
    /// The ground of this moment behind a widget, with text to match.
    func onSky(at date: Date, look: SkyLook) -> some View {
        modifier(WidgetSky(date: date, look: look))
    }
}

/// Tinted Home Screens, the Lock Screen and StandBy bring their own ground, so the sky stays away there.
private struct WidgetSky: ViewModifier {
    let date: Date
    let look: SkyLook
    @Environment(\.colorScheme) private var system
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.showsWidgetContainerBackground) private var showsGround

    func body(content: Content) -> some View {
        content
            .environment(\.spindleSky, hasSky ? sky : nil)
            .environment(\.colorScheme, showsGround && rendering == .fullColor ? scheme : system)
            .containerBackground(for: .widget) {
                Rectangle().fill(SpindleTone.ground)
                    .environment(\.spindleSky, contrast == .increased ? nil : sky)
                    .environment(\.colorScheme, scheme)
            }
    }

    private var hasSky: Bool {
        showsGround && rendering == .fullColor && contrast != .increased
    }

    private var scheme: ColorScheme {
        sky.isDark ? .dark : .light
    }

    private var sky: SpindleSky {
        SpindleSky(at: date, calendar: .current, look: look, isSystemDark: system == .dark)
    }
}

/// Leaves the space empty where there is no sky to draw on.
struct StageView: View {
    @Environment(\.spindleSky) private var sky
    let action: NextAction
    var below: CGFloat = 24

    var body: some View {
        if let sky {
            GlanceScene(action: action, sky: sky, below: below)
        } else {
            Spacer(minLength: 0)
        }
    }
}
