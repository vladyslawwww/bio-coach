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
            .onChange(of: goals.settings) { _, _ in publishGlance() }
            .onChange(of: suggestions.status) { _, status in
                if let status {
                    notice = status
                }
            }
            .onChange(of: appearance) { _, _ in publishGlance() }
            .onChange(of: sensorySafeMode) { _, _ in publishGlance() }
    }

    /// Hands the day to widgets, the Lock Screen and the watch face.
    func publishGlance() {
        // Half-loaded data would show goals as unmet.
        guard hasLoadedRoutine else { return }
        let archive = dailyRoutine.archive
        let input = analyticsInput
        let savedTaps = savedWatchTaps
        Task { await suggestions.refresh(input) }
        Task { await SpindleSurfaces.publish(archive: archive, input: input, savedTaps: savedTaps) }
    }
}
