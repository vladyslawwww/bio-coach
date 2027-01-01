import OSLog
import WidgetKit

enum TodayWidgetSync {
    static func publish(_ snapshot: TodayWidgetSnapshot?, refreshTimeline: Bool = false) {
        guard let snapshot, let file = TodayWidgetSnapshot.sharedFile else { return }
        do {
            let changed = try snapshot.writeIfChanged(to: file)
            if changed || refreshTimeline {
                WidgetCenter.shared.reloadTimelines(ofKind: TodayWidgetSnapshot.widgetKind)
            }
        } catch {
            Logger(subsystem: "io.github.vladyslawwww.spindle", category: "widget")
                .error("Could not save Today widget snapshot.")
        }
    }
}
