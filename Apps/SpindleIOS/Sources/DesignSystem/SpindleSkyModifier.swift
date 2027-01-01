import SpindleDomain
import SwiftUI

extension View {
    /// Gives a whole window the colours of this minute. Increase Contrast keeps the fixed colours.
    func spindleSky(
        _ look: SkyLook, calendar: Calendar = .current, now: @escaping () -> Date = { .now }
    ) -> some View {
        modifier(SpindleSkyModifier(look: look, calendar: calendar, now: now))
    }
}

private struct SpindleSkyModifier: ViewModifier {
    let look: SkyLook
    let calendar: Calendar
    let now: () -> Date
    @Environment(\.colorScheme) private var system
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        TimelineView(.everyMinute) { _ in
            let sky = sky
            content
                .environment(\.spindleSky, contrast == .increased ? nil : sky)
                .preferredColorScheme(look == .system ? nil : sky.isDark ? .dark : .light)
        }
    }

    private var sky: SpindleSky {
        SpindleSky(
            at: now(),
            calendar: calendar,
            look: look,
            isSystemDark: system == .dark,
            minute: AppLaunchScenario.minute
        )
    }
}
