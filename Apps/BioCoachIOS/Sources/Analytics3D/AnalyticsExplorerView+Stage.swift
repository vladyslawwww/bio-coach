import BioCoachAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    var stageCard: some View {
        BioSurfaceCard(tint: lensAccent) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.sceneTitle).font(.headline)
                    Text(report.sceneSubtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if visualMode != .chart2D {
                    Button { resetToken += 1 } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.bold))
                            .padding(8)
                            .background(BioColor.surfaceSunken, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reset 3D camera")
                }
            }
            stageContent
        }
    }

    @ViewBuilder
    private var stageContent: some View {
        if visualMode == .chart2D {
            detailChart2DCard
        } else if report.isEmpty {
            emptyStage
        } else {
            ZStack(alignment: .topLeading) {
                Bio3DSceneView(
                    report: report,
                    mode: visualMode,
                    inspected: $inspected,
                    resetToken: resetToken,
                    isDark: colorScheme == .dark,
                    reduceMotion: reduceMotion || sensorySafe
                )
                .frame(height: 300)
                .clipShape(.rect(cornerRadius: BioRadius.button))
                .accessibilityIdentifier(AccessibilityID.analytics3DViewport)

                if let inspected {
                    inspectedPill(inspected).padding(10)
                } else {
                    Text("Drag to orbit · Pinch to zoom · Tap any bar")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(10)
                }
            }
            rowLegendStrip
        }
    }

    private func inspectedPill(_ point: Bio3DInspectedPoint) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Bio3DSceneBuilder.color(for: point.pillarTag))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(point.headline).font(.caption.weight(.bold))
                Text(point.detail).font(.caption2).foregroundStyle(.secondary)
            }
            Button { inspected = nil } label: {
                Image(systemName: "xmark.circle.fill").font(.caption).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var rowLegendStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(report.rowLabels, id: \.self) { label in
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BioColor.surfaceSunken, in: Capsule())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var emptyStage: some View {
        VStack(spacing: 8) {
            Image(systemName: "cube.transparent").font(.largeTitle).foregroundStyle(lensAccent)
            Text("No data in \(selectedRange.shortLabel)").font(.subheadline.weight(.semibold))
            Text(report.summaryInsight)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }

    var kpiStrip: some View {
        HStack(spacing: BioSpacing.sm) {
            ForEach(report.kpis) { kpi in
                let accent = Bio3DSceneBuilder.color(for: kpi.pillarTag)
                BioSurfaceCard(tint: accent) {
                    Text(kpi.title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text(kpi.value)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let subtitle = kpi.subtitle {
                        Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }

    var insightFooter: some View {
        BioSurfaceCard(tint: lensAccent) {
            HStack(alignment: .top, spacing: BioSpacing.sm) {
                Image(systemName: "sparkles").foregroundStyle(lensAccent)
                Text(report.summaryInsight).font(.caption).foregroundStyle(.secondary)
            }
            if let onAskCoach {
                Button {
                    let topic = selectedLens.title.lowercased()
                    let rangeLabel = selectedRange.shortLabel
                    let prompt = "Analyze my \(topic) over \(rangeLabel) and suggest adjustments."
                    dismiss()
                    onAskCoach(prompt)
                } label: {
                    Label("Ask AI Coach to Deep-Dive", systemImage: "sparkles")
                }
                .buttonStyle(BioSecondaryButtonStyle(accent: lensAccent))
            }
        }
    }
}
