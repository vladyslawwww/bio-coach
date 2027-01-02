import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Personal recaps for calendar weeks, months, quarters, years, and earned milestones.
/// Shows only non-empty recaps and pages backed by real evidence, with calm manual navigation.
struct RecapsView: View {
    let recaps: [PersonalRecap]
    let isInFront: Bool
    let onAskClew: (String) -> Void

    @State private var selectedRecapID: String?
    @State private var pageIndex = 0
    @Environment(\.spindleSky) private var sky
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let skyAbove: CGFloat = 400

    private var activeRecap: PersonalRecap? {
        if let id = selectedRecapID, let match = recaps.first(where: { $0.id == id }) {
            return match
        }
        return recaps.first
    }

    private var activePage: PersonalRecap.Page? {
        guard let recap = activeRecap, !recap.pages.isEmpty else { return nil }
        let clamped = min(max(0, pageIndex), recap.pages.count - 1)
        return recap.pages[clamped]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                if recaps.count > 1 {
                    periodPicker
                        .zIndex(1)
                }
                if let recap = activeRecap, let page = activePage {
                    if recap.pages.count > 1 {
                        progressSegments(count: recap.pages.count)
                            .zIndex(1)
                    }
                    pageContent(page)
                    if typeSize >= .xxLarge {
                        pageControls(recap: recap)
                    }
                    Button("Ask Clew about this recap") {
                        onAskClew(
                            "Tell me more about my \(recap.title.lowercased()) recap (\(recap.periodLabel))."
                        )
                    }
                    .buttonStyle(SpindleSecondaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.recapsAsk)
                } else {
                    emptyState
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Pages differ in height, and Next has to stay under the thumb. Large text needs the room.
            if let recap = activeRecap, typeSize < .xxLarge {
                pageControls(recap: recap)
                    .padding(.horizontal, SpindleSpacing.lg)
                    .padding(.vertical, SpindleSpacing.sm)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .background(SpindlePalette.canvasPrimary)
            }
        }
        .spindleCanvasBackground()
        .navigationTitle("Recaps")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedRecapID) { pageIndex = 0 }
    }

    @ViewBuilder
    private var periodPicker: some View {
        let selection = Binding(
            get: { activeRecap?.id ?? "" },
            set: { selectedRecapID = $0 }
        )
        if typeSize >= .xxLarge {
            Menu {
                ForEach(recaps) { recap in
                    Button("\(recap.title): \(recap.periodLabel)") {
                        selectedRecapID = recap.id
                    }
                }
            } label: {
                HStack(spacing: SpindleSpacing.xs) {
                    Text(activeRecap?.title ?? "Recap")
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                }
                .font(.headline)
            }
            .buttonStyle(SpindleSecondaryButtonStyle())
            .accessibilityLabel("Recap period")
            .accessibilityValue(activeRecap?.title ?? "")
            .accessibilityIdentifier(AccessibilityID.recapsPicker)
        } else {
            Picker("Recap period", selection: selection) {
                ForEach(recaps) { recap in
                    Text(recap.title).tag(recap.id)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(AccessibilityID.recapsPicker)
        }
    }

    private func progressSegments(count: Int) -> some View {
        let clamped = min(max(0, pageIndex), max(0, count - 1))
        return HStack(spacing: 4) {
            ForEach(0 ..< count, id: \.self) { index in
                Capsule()
                    .fill(index <= clamped ? SpindlePalette.ink : SpindlePalette.strokeSubtle)
                    .frame(height: 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(clamped + 1) of \(count)")
    }

    private func pageContent(_ page: PersonalRecap.Page) -> some View {
        let accent = page.pillar.map { pillar in
            sky?.textDye(pillar.order).color ?? SpindlePillar(kind: pillar).color
        }
        return VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(page.eyebrow)
                .font(.subheadline)
                .foregroundStyle(SpindlePalette.inkMuted)
            headlineText(page.headline, accent: accent)
                .font(SpindleType.display(.largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.recapsHeadline)
            Text(page.detail)
                .font(.body)
                .foregroundStyle(SpindlePalette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            if !page.bars.isEmpty {
                RecapBarsView(bars: page.bars)
                    .padding(.top, SpindleSpacing.xs)
            }
            SpindleStage(action: page.scene, skyAbove: Self.skyAbove, isInFront: isInFront)
        }
    }

    private func headlineText(_ words: String, accent: Color?) -> Text {
        if let accent {
            return Text(words, number: accent)
        }
        return Text(words)
    }

    @ViewBuilder
    private func pageControls(recap: PersonalRecap) -> some View {
        let count = recap.pages.count
        let clamped = min(max(0, pageIndex), max(0, count - 1))
        let backButton = Button("Back") {
            pageIndex = max(0, clamped - 1)
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
        .disabled(clamped == 0)
        .accessibilityIdentifier(AccessibilityID.recapsBack)

        let nextButton = Button("Next") {
            pageIndex = min(count - 1, clamped + 1)
        }
        .buttonStyle(SpindlePrimaryButtonStyle())
        .disabled(clamped >= count - 1)
        .accessibilityIdentifier(AccessibilityID.recapsNext)

        let counter = Text("\(clamped + 1) of \(count)")
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(SpindlePalette.inkMuted)
            .accessibilityHidden(true)

        if count < 2 {
            EmptyView()
        } else if typeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                nextButton
                HStack(spacing: SpindleSpacing.md) {
                    backButton
                    Spacer()
                    counter
                }
            }
        } else {
            HStack(spacing: SpindleSpacing.md) {
                backButton
                Spacer()
                counter
                Spacer()
                nextButton
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text("No recaps yet.")
                .font(SpindleType.display(.largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.recapsHeadline)
            Text(
                "Log a few days of movement, training, or check-ins, and your recaps appear here "
                    + "once there is something worth telling."
            )
            .foregroundStyle(SpindlePalette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
            SpindleStage(action: .walk, skyAbove: Self.skyAbove, isInFront: isInFront)
        }
    }
}
