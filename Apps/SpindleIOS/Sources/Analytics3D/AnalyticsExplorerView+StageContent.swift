import SpindleAnalytics
import SwiftUI

extension AnalyticsExplorerView {
    @ViewBuilder
    var stageContent: some View {
        if visualMode == .chart2D {
            detailChart2DCard
        } else if report.isEmpty {
            emptyStage
        } else {
            sceneViewport
            if visualMode == .terrain {
                rowLegendStrip
            }
            dataPointList
        }
    }

    private var sceneViewport: some View {
        ZStack(alignment: .topLeading) {
            Chart3DSceneView(
                report: report,
                mode: visualMode,
                isolatedRow: isolatedRow,
                inspected: $inspected,
                resetToken: resetToken,
                isDark: colorScheme == .dark,
                reduceMotion: reduceMotion || sensorySafe
            )
            .frame(height: 300)
            .background(SpindlePalette.surfaceSunken)
            .clipShape(.rect(cornerRadius: SpindleRadius.chip))
            .accessibilityIdentifier(AccessibilityID.analytics3DViewport)

            if let inspected {
                inspectedPill(inspected).padding(10)
            } else if !dynamicTypeSize.isAccessibilitySize {
                orbitHint
            }
        }
    }

    private var orbitHint: some View {
        Text("Drag to orbit · pinch to zoom · tap a data point")
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(10)
            .allowsHitTesting(false)
    }

    private func inspectedPill(_ point: Chart3DInspectedPoint) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Chart3DSceneBuilder.color(for: point.pillarTag))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(point.headline).font(.footnote.weight(.bold))
                Text(point.detail).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
            Button { inspected = nil } label: {
                Image(systemName: "xmark.circle.fill").font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var dataPointList: some View {
        DisclosureGroup("Data points") {
            if visualMode == .cloud {
                ForEach(report.scatterPoints) { point in
                    dataPointRow(headline: point.headline, detail: point.detail)
                }
            } else {
                ForEach(report.bars.filter { isolatedRow == nil || $0.rowIndex == isolatedRow }) { point in
                    dataPointRow(headline: point.headline, detail: point.detail)
                }
            }
        }
        .font(.subheadline)
        .tint(lensAccent)
    }

    private func dataPointRow(headline: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text(headline).font(.subheadline.weight(.semibold))
            Text(detail).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, SpindleSpacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var emptyStage: some View {
        VStack(spacing: 8) {
            Image(systemName: "cube.transparent").font(.largeTitle).foregroundStyle(lensAccent)
            Text("No data in \(selectedRange.shortLabel)").font(.subheadline.weight(.semibold))
            Text(report.summaryInsight)
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }
}
