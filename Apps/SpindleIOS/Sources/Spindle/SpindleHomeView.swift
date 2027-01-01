import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// The day in plain words: what is next, then one labelled thread per pillar, then the full list on request.
struct SpindleHomeView: View {
    let day: SpindleDay
    let routine: DailyRoutineEvaluation
    let date: Date
    let banner: String?
    let retry: (() -> Void)?
    let toDo: SpindleToDoActions
    let navigator: SpindleNavigator
    let suggestions: SuggestionStore
    /// False while a sheet or another screen covers the day.
    let isInFront: Bool
    @Binding var showsList: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.spindleSky) private var sky

    /// Room above the first line, so the sky reaches the top of the screen and beyond when pulled.
    private static let skyAbove: CGFloat = 400

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                if let banner {
                    SpindleStatusBanner(message: banner, retry: retry)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(AccessibilityID.dayStatusBanner)
                }
                summary
                VStack(spacing: 0) {
                    ForEach(day.bands) { band in
                        SpindleBandRow(band: band) { navigator.open(.strand(band.pillar)) }
                    }
                }
                if let offer = suggestions.offer {
                    SpindleSurfaceCard {
                        SuggestionRow(suggestion: offer) {
                            SuggestionAnswers(suggestion: offer, store: suggestions)
                        }
                    }
                }
                listToggle
                if showsList {
                    SpindleToDoList(routine: routine, actions: toDo, navigator: navigator)
                }
            }
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { askLine }
        .spindleCanvasBackground()
        .navigationTitle(date.formatted(.dateTime.weekday(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Everything") { navigator.open(.everything) }
                    .accessibilityIdentifier(AccessibilityID.dayEverything)
            }
        }
    }

    private var listToggle: some View {
        SpindleDisclosureRow(
            title: day.listTitle(open: routine.items.count(where: \.status.isDueNow)), isOpen: $showsList
        )
        .accessibilityIdentifier(AccessibilityID.dayListToggle)
    }

    // MARK: - The sentence and the next step

    private var summary: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(day.next.headline)
                .font(SpindleType.display(.largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.dayHeadline)
            detail
                .fixedSize(horizontal: false, vertical: true)
            SpindleStage(action: day.next.action, skyAbove: Self.skyAbove, isInFront: isInFront)
            nextStep
        }
        .foregroundStyle(SpindlePalette.ink)
    }

    @ViewBuilder
    private var detail: some View {
        if let pillar = day.next.pillar {
            Text(day.next.detail, number: sky?.textDye(pillar.order).color ?? SpindleColor.dyes[pillar.order])
        } else {
            Text(day.next.detail)
        }
    }

    @ViewBuilder
    private var nextStep: some View {
        if let item = day.nextItem {
            mainButton(item.item.kind.actionTitle) { toDo.start(item) }
        } else if let title = day.next.action.buttonTitle {
            mainButton(title) { navigator.start(day.next.action) }
        }
        if day.next.action != .train, day.bands.contains(where: { $0.pillar == .strength && !$0.isWound }) {
            Button("Start training instead") { navigator.open(.training) }
                .buttonStyle(SpindleTextButtonStyle(fillsWidth: true))
                .font(.body.weight(.semibold))
                .accessibilityIdentifier(AccessibilityID.dayTrainInstead)
        }
    }

    /// Once the day is covered, what is left is an offer and not the main thing.
    @ViewBuilder
    private func mainButton(_ title: String, action: @escaping () -> Void) -> some View {
        if day.isCovered {
            Button(title, action: action)
                .buttonStyle(SpindleSecondaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
        } else {
            Button(title, action: action)
                .buttonStyle(SpindlePrimaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
        }
    }

    private var askLine: some View {
        Button { navigator.open(.clew) } label: {
            // At the largest sizes the full line would cover a third of the screen.
            Text(typeSize.isAccessibilitySize ? "Ask Clew" : "Ask or change anything")
                .font(.body)
                .lineLimit(1)
                .foregroundStyle(SpindlePalette.inkMuted)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 20)
                .overlay { Capsule().strokeBorder(SpindlePalette.strokeSubtle, lineWidth: 1.5) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Clew")
        .accessibilityIdentifier(AccessibilityID.dayAsk)
        .frame(maxWidth: 620)
        .padding(.horizontal, SpindleSpacing.lg)
        .padding(.vertical, SpindleSpacing.sm)
        .frame(maxWidth: .infinity)
        .background(SpindlePalette.canvasPrimary)
    }
}
