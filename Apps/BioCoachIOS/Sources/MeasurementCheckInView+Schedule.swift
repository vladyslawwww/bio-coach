import BioCoachDomain
import SwiftUI

extension MeasurementCheckInView {
    var scheduleSection: some View {
        Section("Reminder schedule") {
            ForEach(1 ... 7, id: \.self) { day in
                Toggle(
                    Calendar.current.weekdaySymbols[day - 1],
                    isOn: Binding(get: { weekdays.contains(day) }, set: { enabled in
                        if enabled {
                            weekdays.insert(day)
                        } else {
                            weekdays.remove(day)
                        }
                    })
                )
            }
            DatePicker("Check-in time", selection: $scheduleTime, displayedComponents: .hourAndMinute)
            Button("Save schedule") {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: scheduleTime)
                Task {
                    await store.saveSchedule(
                        weekdays: weekdays,
                        minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                    )
                }
            }
            .accessibilityIdentifier(AccessibilityID.measurementSaveSchedule)
        }
    }
}
