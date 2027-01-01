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
    @Binding var showsList: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                if let banner {
                    SpindleStatusBanner(message: banner, retry: retry)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(AccessibilityID.dayStatusBanner)
                }
                summary
                VStack(spacing: 0) { ForEach(day.bands) { row($0) } }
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

    // MARK: - One labelled thread per pillar

    private func row(_ band: SpindleBand) -> some View {
        Button { navigator.open(.strand(band.pillar)) } label: {
            let layout = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            VStack(alignment: .leading, spacing: 8) {
                layout {
                    Text(band.pillar.title).font(.body.weight(.semibold)).foregroundStyle(SpindlePalette.ink)
                    if typeSize < .xxLarge {
                        Spacer(minLength: SpindleSpacing.sm)
                    }
                    Text(band.reading).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                }
                SpindleThreadShape(progress: band.progress ?? 0)
                    .fill(SpindlePillar(kind: band.pillar).color)
                    .opacity(band.progress == nil ? 0.45 : 1)
                    .frame(height: 10)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(band.pillar.title)
        .accessibilityValue(spoken(band))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.dayThread)
    }

    private var listToggle: some View {
        let left = routine.items.count(where: \.status.isDueNow)
        return Button {
            withAnimation(SpindleMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                showsList.toggle()
            }
        } label: {
            HStack {
                Text(left == 0 ? "Today's list" : "Today's list, \(left) left").font(.body.weight(.semibold))
                Spacer()
                Image(systemName: showsList ? "chevron.up" : "chevron.down")
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(SpindlePalette.ink)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsList ? "Open" : "Closed")
        .accessibilityIdentifier(AccessibilityID.dayListToggle)
    }

    private func spoken(_ band: SpindleBand) -> String {
        guard let progress = band.progress else { return band.reading }
        let state = band.isWound ? "Done" : "\(Int((progress * 100).rounded())) percent"
        return "\(band.reading). \(state)"
    }

    // MARK: - The sentence and the next step

    private var summary: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(day.headline)
                .font(SpindleType.display(.largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.dayHeadline)
            Text(day.detail)
                .font(.body)
                .foregroundStyle(SpindlePalette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            nextStep.padding(.top, SpindleSpacing.sm)
        }
        .foregroundStyle(SpindlePalette.ink)
    }

    @ViewBuilder
    private var nextStep: some View {
        let isStrengthOpen = day.bands.first { $0.pillar == .strength }.map { !$0.isWound } ?? true
        if let item = day.nextItem {
            if day.bands.allSatisfy(\.isWound) {
                // The day is complete, so what is left is an offer and not the main thing.
                Button(item.item.kind.actionTitle) { toDo.start(item) }
                    .buttonStyle(SpindleSecondaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
            } else {
                Button(item.item.kind.actionTitle) { toDo.start(item) }
                    .buttonStyle(SpindlePrimaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
            }
            if item.item.kind != .workoutOrMVS, isStrengthOpen {
                Button("Start training instead") { navigator.open(.training) }
                    .buttonStyle(SpindleTextButtonStyle(fillsWidth: true))
                    .font(.body.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.dayTrainInstead)
            }
        } else if isStrengthOpen {
            Button("Start training") { navigator.open(.training) }
                .buttonStyle(SpindlePrimaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
        }
    }

    private var askLine: some View {
        Button { navigator.open(.coach) } label: {
            // At the largest sizes the full line would cover a third of the screen.
            Text(typeSize.isAccessibilitySize ? "Ask Coach" : "Ask or change anything")
                .font(.body)
                .lineLimit(1)
                .foregroundStyle(SpindlePalette.inkMuted)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 20)
                .overlay { Capsule().strokeBorder(SpindlePalette.strokeSubtle, lineWidth: 1.5) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Coach")
        .accessibilityIdentifier(AccessibilityID.dayAsk)
        .frame(maxWidth: 620)
        .padding(.horizontal, SpindleSpacing.lg)
        .padding(.vertical, SpindleSpacing.sm)
        .frame(maxWidth: .infinity)
        .background(SpindlePalette.canvasPrimary)
    }
}

extension RoutineItemKind {
    /// Names what the button does.
    var actionTitle: String {
        switch self {
        case .weighIn: "Weigh in"
        case .bodyMeasurements: "Take measurements"
        case .moodEnergyCheckIn: "Check in"
        case .morningSupplements: "Take morning stack"
        case .caffeineLog: "Log coffee"
        case .hydrationTarget: "Log one bottle"
        case .workoutOrMVS: "Start training"
        case .eveningSupplements: "Take evening stack"
        case .eveningCloseout: "Close the day"
        }
    }
}
