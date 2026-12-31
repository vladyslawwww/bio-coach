import SpindleAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    var stageCard: some View {
        SpindleSurfaceCard {
            if visualMode != .chart2D {
                stageHeader
            }
            stageContent
        }
    }

    private var stageHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(report.sceneTitle).font(.headline)
                Text(report.sceneSubtitle).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
            Spacer()
            if visualMode != .chart2D {
                Button { resetToken += 1 } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.footnote.weight(.bold))
                        .padding(8)
                        .background(SpindlePalette.surfaceSunken, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset 3D camera")
            }
        }
    }

    var insightFooter: some View {
        SpindleSurfaceCard {
            HStack(alignment: .top, spacing: SpindleSpacing.sm) {
                Image(systemName: "sparkles").foregroundStyle(lensAccent)
                Text(report.summaryInsight).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
            if let onAskCoach {
                Button {
                    let topic = selectedLens == .training
                        ? (selectedMuscle.map { "\($0.displayName) training" } ?? "training")
                        : selectedLens.title.lowercased()
                    let prompt =
                        "Analyze my \(topic) over \(selectedRange.shortLabel) and suggest adjustments."
                    dismiss()
                    onAskCoach(prompt)
                } label: {
                    Label("Ask Coach", systemImage: "sparkles")
                }
                .buttonStyle(SpindleSecondaryButtonStyle())
            }
        }
    }
}
