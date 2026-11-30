import BioCoachDomain
import SwiftUI

extension WellnessRoutineView {
    var waterSection: some View {
        Section("Water") {
            if let cue = store.snapshot.waterRoutine?.cue {
                LabeledContent(
                    "Routine cue",
                    value: "\(cue.anchorID) · " +
                        cue.scheduledTime.formatted(date: .omitted, time: .shortened)
                )
            }
            HStack {
                TextField("Bottle amount", text: $bottleAmount)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier(AccessibilityID.wellnessBottleAmount)
                Text("mL").foregroundStyle(.secondary)
            }
            Button("Save bottle amount") {
                guard let amount = Int(bottleAmount) else { return }
                Task { await store.saveWaterRoutine(amountMillilitres: amount, cue: cue) }
            }
            .accessibilityIdentifier(AccessibilityID.wellnessSaveBottle)
            HStack {
                TextField("Custom amount", text: $customAmount)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier(AccessibilityID.wellnessCustomAmount)
                Text("mL").foregroundStyle(.secondary)
            }
            Button("Log custom amount") {
                guard let amount = Int(customAmount) else { return }
                Task { await store.logCustomWater(amountMillilitres: amount, at: Date()) }
            }
            .accessibilityIdentifier(AccessibilityID.wellnessLogCustomWater)
        }
    }

    var supplementSection: some View {
        Section("Supplement schedule") {
            if let schedule = store.snapshot.activeSupplementSchedule {
                LabeledContent(
                    "Current",
                    value: "\(schedule.name) · \(schedule.amount) \(schedule.unit)"
                )
                LabeledContent("Scheduled", value: schedule.scheduledMinuteOfDay.formattedRoutineTime)
                if let cue = schedule.cue {
                    LabeledContent(
                        "Cue",
                        value: "\(cue.anchorID) · " +
                            cue.scheduledTime.formatted(date: .omitted, time: .shortened)
                    )
                }
                Button("Log scheduled supplement") {
                    Task { await store.logSupplement(at: Date()) }
                }
                .accessibilityIdentifier(AccessibilityID.wellnessLogSupplement)
            }
            TextField("Supplement name", text: $supplementName)
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementName)
            TextField("Amount", text: $supplementAmount)
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementAmount)
            TextField("Unit", text: $supplementUnit)
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementUnit)
            DatePicker("Time", selection: $scheduledTime, displayedComponents: .hourAndMinute)
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementTime)
            Button("Save supplement schedule") {
                Task {
                    await store.saveSupplementSchedule(
                        name: supplementName,
                        amount: supplementAmount,
                        unit: supplementUnit,
                        scheduledMinuteOfDay: scheduledTime.routineMinuteOfDay,
                        cue: cue
                    )
                }
            }
            .accessibilityIdentifier(AccessibilityID.wellnessSaveSupplement)
        }
    }

    @ViewBuilder
    var anchorSection: some View {
        if !anchorID.isEmpty {
            Section("Routine cue anchor") {
                TextField("Routine name", text: $anchorID)
                    .accessibilityIdentifier(AccessibilityID.wellnessAnchorName)
                DatePicker("Anchor time", selection: $anchorTime, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier(AccessibilityID.wellnessAnchorTime)
                DatePicker(
                    "Move anchor to",
                    selection: $movedAnchorTime,
                    displayedComponents: .hourAndMinute
                )
                Button("Move routine cue") {
                    Task { await store.moveRoutineAnchor(id: anchorID, to: movedAnchorTime) }
                }
                .accessibilityIdentifier(AccessibilityID.wellnessMoveCue)
            }
        } else {
            Section("Routine cue anchor") {
                TextField("Optional routine name", text: $anchorID)
                    .accessibilityIdentifier(AccessibilityID.wellnessAnchorName)
                DatePicker("Anchor time", selection: $anchorTime, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier(AccessibilityID.wellnessAnchorTime)
                Text("Add a routine name to attach water and supplement cues to its time.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
