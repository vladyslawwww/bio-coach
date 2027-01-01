import SwiftUI

/// A scene that moves slowly and changes shape when the next action does. Put words beside it: VoiceOver
/// skips it.
struct SpindleSceneView: View {
    let scene: SpindleScene
    let sky: SpindleSky
    /// Set for widgets, and whenever someone asked for less movement.
    var isStill = false
    /// Sky above the threads, for words.
    var above = 0.0
    /// Plain ground under the threads.
    var below = 0.0

    /// A moment in which every scene looks complete.
    private static let stillTime = 2.0
    private static let changeDuration = 1.5

    @State private var from: SpindleScene?
    @State private var changedAt = Date.distantPast
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { timeline in
            Canvas { context, size in
                painter(at: timeline.date, size: size).draw(in: &context, size: size)
            }
        }
        .accessibilityHidden(true)
        .onChange(of: scene) { old, _ in
            from = old
            changedAt = .now
        }
    }

    private func painter(at date: Date, size: CGSize) -> SpindleScenePainter {
        let share = isStill ? 1 : min(1, max(0, date.timeIntervalSince(changedAt) / Self.changeDuration))
        return SpindleScenePainter(
            sky: sky,
            from: from ?? scene,
            to: scene,
            share: share < 0.5 ? 4 * pow(share, 3) : 1 - pow(2 - 2 * share, 3) / 2,
            time: isStill ? Self.stillTime : Self.stillTime + max(0, date.timeIntervalSince(start)),
            stage: CGRect(x: 0, y: above, width: size.width, height: max(1, size.height - above - below))
        )
    }
}
