import SwiftUI

extension FitNotesTrainView {
    var dateSwitcher: some View {
        HStack(spacing: BioSpacing.md) {
            Button { fitNotes.shiftDay(by: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous day")
            .accessibilityIdentifier(AccessibilityID.trainPrevDay)
            dateTitleButton
                .buttonStyle(BioTextButtonStyle())
            Button { fitNotes.shiftDay(by: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next day")
            .accessibilityIdentifier(AccessibilityID.trainNextDay)
        }
        .padding(.bottom, BioSpacing.xs)
    }

    private var dateTitleButton: some View {
        Button { showDatePicker = true } label: {
            HStack(spacing: 4) {
                Text(dateHeading)
                    .font(.headline)
                    .foregroundStyle(BioColor.ink)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(BioColor.inkMuted)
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
        if Calendar.current.isDateInToday(fitNotes.selectedDate) {
            return "Today, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        if Calendar.current.isDateInYesterday(fitNotes.selectedDate) {
            return "Yesterday, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        return fitNotes.selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}
