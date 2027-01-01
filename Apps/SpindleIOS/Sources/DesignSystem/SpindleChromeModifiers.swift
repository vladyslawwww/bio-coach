import SwiftUI

extension View {
    func spindleCanvasBackground() -> some View {
        background(SpindlePalette.canvasPrimary, ignoresSafeAreaEdges: .all)
    }

    /// A raised or sunken area. Use one only where content truly sits apart, such as an input or a sheet
    /// group.
    func spindleCardChrome(radius: CGFloat = SpindleRadius.card, sunken: Bool = false) -> some View {
        background(
            sunken ? SpindlePalette.surfaceSunken : SpindlePalette.surfaceCard,
            in: .rect(cornerRadius: radius, style: .continuous)
        )
    }
}

/// A `Form` on brand surfaces instead of the system grey.
struct SpindleForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            Group { content }.listRowBackground(Rectangle().fill(SpindlePalette.surfaceCard))
        }
        .scrollContentBackground(.hidden)
        .spindleCanvasBackground()
        // An ink switch would hide its white knob, so switches keep the colour everyone knows.
        .toggleStyle(SwitchToggleStyle(tint: Color(uiColor: .systemGreen)))
    }
}

/// A `List` on brand surfaces instead of the system grey.
struct SpindleList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List {
            Group { content }.listRowBackground(Rectangle().fill(SpindlePalette.surfaceCard))
        }
        .scrollContentBackground(.hidden)
        .spindleCanvasBackground()
        // An ink switch would hide its white knob, so switches keep the colour everyone knows.
        .toggleStyle(SwitchToggleStyle(tint: Color(uiColor: .systemGreen)))
    }
}

/// Navigation titles in the brand face. Applied once at launch.
@MainActor
enum SpindleNavigationType {
    static func apply() {
        let metrics = UIFontMetrics(forTextStyle: .headline)
        guard let title = UIFont(name: SpindleType.fontName, size: 18) else { return }
        UINavigationBar.appearance().titleTextAttributes = [
            .font: metrics.scaledFont(for: title, maximumPointSize: 24),
        ]
        if let large = UIFont(name: SpindleType.fontName, size: 35) {
            UINavigationBar.appearance().largeTitleTextAttributes = [
                .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large, maximumPointSize: 52),
            ]
        }
    }
}
