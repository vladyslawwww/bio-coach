import SwiftUI

extension FitNotesTrainView {
    var dateSwitcher: some View {
        HStack(spacing: SpindleSpacing.md) {
            Button { fitNotes.shiftDay(by: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous day")
            .accessibilityIdentifier(AccessibilityID.trainPrevDay)
            dateTitleButton
                .buttonStyle(SpindleTextButtonStyle())
            Button { fitNotes.shiftDay(by: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next day")
            .accessibilityIdentifier(AccessibilityID.trainNextDay)
        }
        .padding(.bottom, SpindleSpacing.xs)
    }

    private var dateTitleButton: some View {
        Button { showDatePicker = true } label: {
            HStack(spacing: 4) {
                Text(dateHeading)
                    .font(.headline)
                    .foregroundStyle(SpindlePalette.ink)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainDatePicker)
    }

    var datePickerSheet: some View {
        NavigationStack {
            VStack {
                DatePicker("Date", selection: $fitNotes.selectedDate, displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .padding()
                Spacer()
            }
            .navigationTitle("Select date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if fitNotes.isSelectedToday == false {
                        Button("Today") {
                            fitNotes.jumpToToday()
                            showDatePicker = false
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showDatePicker = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    var dateHeading: String {
        if fitNotes.isSelectedToday {
            return "Today, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        if Calendar.current.isDateInYesterday(fitNotes.selectedDate) {
            return "Yesterday, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        return fitNotes.selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}
