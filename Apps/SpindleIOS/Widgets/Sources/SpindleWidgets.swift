import SwiftUI
import WidgetKit

@main
struct SpindleWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterWidget()
        RestActivityWidget()
        RoutineActivityWidget()
        WaterControl()
        TrainingControl()
        CoachControl()
    }
}
