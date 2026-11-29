import BioCoachDomain
import SwiftUI

struct CalendarPickerSection: View {
    let calendars: [CalendarSourceInfo]
    let selectedIds: Set<String>
    let onToggle: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Calendars")
                .font(.headline)
            ForEach(Array(calendars.enumerated()), id: \.element.id) { index, calendar in
                calendarRow(calendar: calendar, index: index)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.calendarPickerSection)
    }

    @ViewBuilder
    private func calendarRow(calendar: CalendarSourceInfo, index: Int) -> some View {
        let isSelected = selectedIds.contains(calendar.id)
        let rowButton = Button {
            onToggle(calendar.id)
        } label: {
            HStack {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                Text(calendar.title)
                    .foregroundStyle(.primary)
                Spacer()
                if let account = calendar.accountName {
                    Text(account)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)

        if index == 0 {
            rowButton.accessibilityIdentifier(AccessibilityID.calendarToggleButton)
        } else if index == 1 {
            rowButton.accessibilityIdentifier(AccessibilityID.calendarSecondaryToggleButton)
        } else {
            rowButton
        }
    }
}

struct ManualPlanSection: View {
    @Bindable var viewModel: CalendarPlanViewModel

    private var isFixedMVSDuration: Bool {
        viewModel.manualActivityKind == .minimumViableSession
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manual Local Plan")
                .font(.headline)

            Picker("Activity", selection: $viewModel.manualActivityKind) {
                Text("Gym").tag(PlannedActivityKind.gym)
                Text("Walk").tag(PlannedActivityKind.walk)
                Text("15m MVS").tag(PlannedActivityKind.minimumViableSession)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(AccessibilityID.calendarManualActivityPicker)

            Stepper(
                "Start: \(String(format: "%02d:00", viewModel.manualStartHour))",
                value: $viewModel.manualStartHour,
                in: 6 ... 21
            )
            .accessibilityIdentifier(AccessibilityID.calendarManualStartStepper)

            Picker("Duration", selection: $viewModel.manualDurationMinutes) {
                Text("15 min").tag(15)
                Text("30 min").tag(30)
                Text("45 min").tag(45)
                Text("60 min").tag(60)
            }
            .pickerStyle(.segmented)
            .disabled(isFixedMVSDuration)
            .accessibilityIdentifier(AccessibilityID.calendarManualDurationPicker)

            if isFixedMVSDuration {
                Text("Duration fixed at 15 min for Minimum Viable Session.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Save Manual Plan") {
                Task { await viewModel.scheduleManualPlan() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarManualPlanButton)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct SavedPlansSection: View {
    let viewModel: CalendarPlanViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved Local Plans")
                .font(.headline)

            ForEach(Array(viewModel.savedBlocks.enumerated()), id: \.element.id) { index, block in
                savedRow(block: block, isFirst: index == 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.calendarSavedPlansList)
    }

    private func savedRow(block: PlannedActivityBlock, isFirst: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.label(for: block.activityKind))
                    .font(.subheadline.bold())
                Text(viewModel.formatSlotSummary(block))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            deleteControl(blockId: block.id, isFirst: isFirst)
        }
    }

    @ViewBuilder
    private func deleteControl(blockId: UUID, isFirst: Bool) -> some View {
        let deleteButton = Button("Delete", role: .destructive) {
            Task { await viewModel.deleteBlock(id: blockId) }
        }
        .buttonStyle(.bordered)

        if isFirst {
            deleteButton.accessibilityIdentifier(AccessibilityID.calendarDeleteBlockButton)
        } else {
            deleteButton
        }
    }
}
