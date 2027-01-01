import SpindleDomain
import SwiftUI

extension AppRootView {
    /// Everything a goal is read from. Widgets follow when any of it changes.
    func withGlance(_ content: some View) -> some View {
        content
            .onChange(of: wellness.snapshot) { _, _ in publishGlance() }
            .onChange(of: health.snapshots) { _, _ in publishGlance() }
            .onChange(of: measurements.snapshot) { _, _ in publishGlance() }
            .onChange(of: dailyRoutine.archive) { _, _ in publishGlance() }
            .onReceive(
                NotificationCenter.default.publisher(for: .spindleWatchWorkoutSaved)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                Task {
                    await trainingStore.loadHistory()
                    publishGlance()
                }
            }
    }

    /// Hands the day to widgets, the Lock Screen and the watch face.
    func publishGlance() {
        // Half-loaded data would show goals as unmet.
        guard hasLoadedRoutine else { return }
        let archive = dailyRoutine.archive
        let input = analyticsInput
        Task { await SpindleSurfaces.publish(archive: archive, input: input) }
    }
}
