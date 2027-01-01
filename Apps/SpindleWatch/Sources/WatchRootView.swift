import SpindleDomain
import SpindleSync
import SwiftUI
import WatchKit

struct WatchRootView: View {
    private enum Page: Hashable {
        case next, goals, water, training
    }

    let model: WatchLoggerModel
    @Bindable var store: WatchDayStore
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var page = Page.next
    @State private var showsTraining = false
    @State private var openedLink: SpindleLink?

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let sky = SpindleSky(at: context.date, calendar: .current, look: .dark)
                pages(at: context.date)
                    .environment(\.spindleSky, contrast == .increased ? nil : sky)
                    .containerBackground(
                        contrast == .increased ? SpindleColor.ground : sky.base.color,
                        for: .navigation
                    )
            }
            .navigationDestination(isPresented: $showsTraining) {
                WatchTrainingView(model: model)
            }
        }
        .foregroundStyle(SpindleColor.ink)
        .tint(SpindleColor.ink)
        .task {
            await model.start()
            // A tap on the watch face asked for its own page.
            if openedLink == nil || openedLink == .training {
                showsTraining = model.draft != nil
            }
        }
        .onChange(of: model.draft == nil) { _, isOver in
            if isOver {
                showsTraining = false
            }
        }
        .alert("Could not save on your Watch", isPresented: $store.couldNotSave) {
            Button("OK") {}
        } message: {
            Text("Keep Spindle open until your iPhone is near.")
        }
        .onOpenURL { url in
            if let link = SpindleLink(url: url) {
                open(link)
            }
        }
    }

    private func pages(at date: Date) -> some View {
        let day = store.today(at: date)
        return TabView(selection: $page) {
            Group {
                NextPage(
                    day: day,
                    date: date,
                    finish: { step in
                        guard let day else { return }
                        perform(.finishStep(id: step.id, dayID: day.dayID))
                    },
                    startTraining: { startTraining(isShort: false) },
                    logBottle: { perform(.logBottle) },
                    isInFront: page == .next && !showsTraining
                )
                .tag(Page.next)
                GoalsPage(day: day).tag(Page.goals)
                WaterPage(water: day?.water) { perform(.logBottle) }.tag(Page.water)
                WatchTrainingPage(model: model, start: startTraining) { showsTraining = true }
                    .tag(Page.training)
            }
            .scenePadding(.horizontal)
        }
        .tabViewStyle(.verticalPage)
    }

    private func perform(_ action: SurfaceAction) {
        WKInterfaceDevice.current().play(.success)
        Task { await store.perform(action) }
    }

    private func startTraining(isShort: Bool) {
        Task {
            await model.startSession(minimumViable: isShort)
            showsTraining = model.draft != nil
        }
    }

    private func open(_ link: SpindleLink) {
        openedLink = link
        showsTraining = link == .training && model.draft != nil
        page = switch link {
        case .training: .training
        case .water: .water
        case .today: .goals
        default: .next
        }
    }
}

/// Dark text on ink. The system's prominent style would put white text on it.
struct WatchPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(SpindleColor.ground)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(SpindleColor.ink, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.5)
    }
}
