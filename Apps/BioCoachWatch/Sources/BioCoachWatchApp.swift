import SwiftUI

@main
struct BioCoachWatchApp: App {
    @State private var model = WatchLoggerModel(services: .live())

    var body: some Scene {
        WindowGroup {
            WatchRootView(model: model)
        }
    }
}
