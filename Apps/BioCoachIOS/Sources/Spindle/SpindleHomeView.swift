import BioCoachAnalytics
import BioCoachDomain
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
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BioSpacing.lg) {
                if let banner {
                    BioStatusBanner(message: banner, retry: retry)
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
            .padding(.horizontal, BioSpacing.lg)
            .padding(.vertical, BioSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { askLine }
        .bioCanvasBackground()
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
                    Text(band.pillar.title).font(.body.weight(.semibold)).foregroundStyle(BioColor.ink)
                    if typeSize < .xxLarge {
                        Spacer(minLength: BioSpacing.sm)
                    }
                    Text(band.reading).font(.subheadline).foregroundStyle(BioColor.inkMuted)
                }
                SpindleThreadShape(progress: band.progress ?? 0)
                    .fill(BioPillar(kind: band.pillar).color)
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
            withAnimation(BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                showsList.toggle()
            }
        } label: {
            HStack {
                Text(left == 0 ? "Today's list" : "Today's list, \(left) left").font(.body.weight(.semibold))
                Spacer()
                Image(systemName: showsList ? "chevron.up" : "chevron.down")
                    .foregroundStyle(BioColor.inkMuted)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(BioColor.ink)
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
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            Text(day.headline)
                .font(SpindleType.display(.largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.dayHeadline)
            Text(day.detail)
                .font(.body)
                .foregroundStyle(BioColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            nextStep.padding(.top, BioSpacing.sm)
        }
        .foregroundStyle(BioColor.ink)
    }

    @ViewBuilder
    private var nextStep: some View {
        let isStrengthOpen = day.bands.first { $0.pillar == .strength }.map { !$0.isWound } ?? true
        if let item = day.nextItem {
            if day.bands.allSatisfy(\.isWound) {
                // The day is complete, so what is left is an offer and not the main thing.
                Button(item.item.kind.actionTitle) { toDo.start(item) }
                    .buttonStyle(BioSecondaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
            } else {
                Button(item.item.kind.actionTitle) { toDo.start(item) }
                    .buttonStyle(BioPrimaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
            }
            if item.item.kind != .workoutOrMVS, isStrengthOpen {
                Button("Start training instead") { navigator.open(.training) }
                    .buttonStyle(BioTextButtonStyle(fillsWidth: true))
                    .font(.body.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.dayTrainInstead)
            }
        } else if isStrengthOpen {
            Button("Start training") { navigator.open(.training) }
                .buttonStyle(BioPrimaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.dayPrimaryAction)
        }
    }

    private var askLine: some View {
        Button { navigator.open(.coach) } label: {
            // At the largest sizes the full line would cover a third of the screen.
            Text(typeSize.isAccessibilitySize ? "Ask Coach" : "Ask or change anything")
                .font(.body)
                .lineLimit(1)
                .foregroundStyle(BioColor.inkMuted)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 20)
                .overlay { Capsule().strokeBorder(BioColor.strokeSubtle, lineWidth: 1.5) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Coach")
        .accessibilityIdentifier(AccessibilityID.dayAsk)
        .frame(maxWidth: 620)
        .padding(.horizontal, BioSpacing.lg)
        .padding(.vertical, BioSpacing.sm)
        .frame(maxWidth: .infinity)
        .background(BioColor.canvasPrimary)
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
