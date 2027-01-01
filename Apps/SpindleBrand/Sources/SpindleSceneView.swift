import SwiftUI

/// A scene that moves slowly and changes shape when the next action does. Put words beside it: VoiceOver
/// skips it.
struct SpindleSceneView: View {
    let scene: SpindleScene
    let sky: SpindleSky
    /// Set for widgets, the calm setting, and whenever something covers the scene.
    var isStill = false
    /// Sky above the threads, for words.
    var above = 0.0

    /// A moment in which every scene looks complete.
    private static let stillTime = 2.0
    private static let changeDuration = 1.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.scenePhase) private var phase
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var from: SpindleScene?
    @State private var changedAt = Date.distantPast
    /// How long the scene has moved, without the breaks, so it goes on from where it stopped.
    @State private var moved = 0.0
    @State private var startedAt: Date?

    private var isPaused: Bool {
        isStill || reduceMotion || isDimmed || savesPower || phase != .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isPaused)) { timeline in
            Canvas { context, size in
                painter(at: timeline.date, size: size).draw(in: &context, size: size)
            }
        }
        .accessibilityHidden(true)
        .onChange(of: scene) { old, _ in
            // A change nobody could see is not played back later.
            from = isPaused ? nil : old
            changedAt = isPaused ? .distantPast : .now
        }
        .onChange(of: isPaused, initial: true) { _, isPaused in
            if let startedAt {
                moved += Date.now.timeIntervalSince(startedAt)
            }
            startedAt = isPaused ? nil : .now
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                .receive(on: RunLoop.main)
        ) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }

    private func painter(at date: Date, size: CGSize) -> SpindleScenePainter {
        let share = isPaused ? 1 : min(1, max(0, date.timeIntervalSince(changedAt) / Self.changeDuration))
        let moving = startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0
        return SpindleScenePainter(
            sky: sky,
            from: from ?? scene,
            to: scene,
            share: share < 0.5 ? 4 * pow(share, 3) : 1 - pow(2 - 2 * share, 3) / 2,
            time: Self.stillTime + moved + moving,
            stage: CGRect(x: 0, y: above, width: size.width, height: max(1, size.height - above))
        )
    }
}
