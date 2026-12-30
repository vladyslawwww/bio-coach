import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension ProgressMilestonesSheet {
    @ViewBuilder
    var pillarCalendarSection: some View {
        if calendarInput != nil {
            Section("Pillar Goal Calendar") {
                Button {
                    showPillarCalendar = true
                } label: {
                    Label("Open Monthly Pillar Calendar", systemImage: "calendar")
                }
            }
        }
    }

    @ViewBuilder
    var pillarCalendarSheetContent: some View {
        if let calendarInput {
            NavigationStack {
                ScrollView {
                    PillarGoalCalendarCard(
                        input: calendarInput,
                        thresholds: pillarThresholds,
                        calendar: calendarInput.calendar,
                        referenceDate: calendarInput.referenceDate,
                        isPrimarySurface: false
                    )
                    .padding(BioSpacing.md)
                }
                .bioCanvasBackground()
                .navigationTitle("Pillar Calendar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { showPillarCalendar = false } }
            }
            .environment(\.bioSensorySafe, sensorySafe)
        }
    }
}
