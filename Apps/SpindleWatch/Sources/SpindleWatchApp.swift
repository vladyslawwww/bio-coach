import SwiftUI

@main
struct SpindleWatchApp: App {
    @State private var model = WatchLoggerModel(services: .live())

    var body: some Scene {
        WindowGroup {
            WatchRootView(model: model)
        }
    }
}
