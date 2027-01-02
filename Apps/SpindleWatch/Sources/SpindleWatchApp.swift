import SpindleSync
import SwiftUI
import WatchConnectivity

@main
struct SpindleWatchApp: App {
    private let model: WatchLoggerModel
    private let store: WatchDayStore

    init() {
        let (handoffs, arrived) = AsyncStream.makeStream(of: WatchHandoff.self)
        let (connections, connected) = AsyncStream.makeStream(of: Void.self)
        let folder = Self.isDemo
            ? URL.temporaryDirectory.appending(path: "SpindleWatchDemo")
            : URL.applicationSupportDirectory.appending(path: "SpindleWatch")
        let services = WatchServices.live(
            folder: folder, onHandoff: { arrived.yield($0) }, onReachable: { connected.yield() }
        )
        let transport = services.transport
        let store = WatchDayStore(
            file: folder.appending(path: "watch-day.plist"),
            glances: Self.isDemo ? TodayGlanceFile(url: nil) : .shared,
            send: { try await transport.send($0) }
        )
        #if DEBUG
            if let demo = WatchDemoDay.current {
                store.receive(demo.handoff(now: .now))
            }
        #endif
        self.store = store
        let model = WatchLoggerModel(services: services) { store.day.handoff }
        self.model = model
        Task {
            for await handoff in handoffs {
                store.receive(handoff)
            }
        }
        Task {
            // Whatever waited while the iPhone was away goes out by itself.
            for await _ in connections {
                await store.sendWaiting()
                await model.retrySync()
            }
        }
        // Right at launch, because the iPhone can start the app in the background.
        if !Self.isDemo {
            transport.activate()
        }
    }

    /// A demo keeps to its own folder, never touches the watch face and never talks to the iPhone.
    private static var isDemo: Bool {
        #if DEBUG
            WatchDemoDay.current != nil
        #else
            false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView(model: model, store: store)
        }
        .backgroundTask(.watchConnectivity) {
            // Stay awake until everything the iPhone sent has been handed over.
            while WCSession.default.hasContentPending {
                do {
                    try await Task.sleep(for: .milliseconds(200))
                } catch { return }
            }
        }
    }
}
