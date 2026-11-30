import BioCoachDomain
import SwiftUI

struct WellnessRoutineView: View {
    let store: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss
    @State private var bottleAmount = ""
    @State private var customAmount = ""
    @State private var supplementName = ""
    @State private var supplementAmount = ""
    @State private var supplementUnit = ""
    @State private var scheduledTime = Date()
    @State private var anchorID = ""
    @State private var anchorTime = Date()
    @State private var movedAnchorTime = Date()

    var body: some View {
        NavigationStack {
            Form {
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

                if let proposal = store.snapshot.pendingProposal {
                    Section("Supplement proposal") {
                        Text(proposal.reason)
                        LabeledContent("Evidence", value: proposal.evidence)
                        LabeledContent("Uncertainty", value: proposal.uncertainty)
                        Text("Your current schedule stays active until you approve this change.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Approve proposed schedule") { Task { await store.approveProposal() } }
                            .accessibilityIdentifier(AccessibilityID.wellnessApproveProposal)
                        Button("Keep current schedule") { Task { await store.rejectProposal() } }
                            .accessibilityIdentifier(AccessibilityID.wellnessRejectProposal)
                    }
                }

                if let pauseProposal = store.snapshot.pendingPauseProposal {
                    Section("Possible calendar disruption") {
                        Text(pauseProposal.reason)
                        LabeledContent(
                            "From",
                            value: pauseProposal.startDate.formatted(date: .abbreviated, time: .omitted)
                        )
                        LabeledContent(
                            "Through",
                            value: pauseProposal.endDate.formatted(date: .abbreviated, time: .omitted)
                        )
                        Text("Nothing changes until you confirm. Your existing logs stay saved.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Pause routine for these dates") { Task { await store.confirmPause() } }
                            .accessibilityIdentifier(AccessibilityID.wellnessConfirmPause)
                        Button("Keep routine as it is") { Task { await store.dismissPauseProposal() } }
                            .accessibilityIdentifier(AccessibilityID.wellnessDismissPause)
                    }
                }

                if let pause = store.snapshot.routinePause, pause.isActive(at: Date()) {
                    Section("Routine pause") {
                        Text("Prompts are paused. Water and supplement logs remain available.")
                        LabeledContent(
                            "Resume date",
                            value: pause.endDate.formatted(date: .abbreviated, time: .omitted)
                        )
                        Button("Resume routine now") { Task { await store.endPause(at: Date()) } }
                            .accessibilityIdentifier(AccessibilityID.wellnessEndPause)
                    }
                }

                Section("Recent logs") {
                    ForEach(store.snapshot.waterLogs.suffix(5).reversed()) { log in
                        LabeledContent(
                            "Water · \(log.entryKind == .configuredBottle ? "bottle" : "custom")",
                            value: "\(log.amountMillilitres) mL · " +
                                log.loggedAt.formatted(date: .omitted, time: .shortened)
                        )
                        .swipeActions {
                            Button("Delete", role: .destructive) {
                                Task { await store.deleteWaterLog(log) }
                            }
                            .accessibilityIdentifier(AccessibilityID.wellnessDeleteWaterLog)
                        }
                    }
                    ForEach(store.snapshot.supplementLogs.suffix(5).reversed()) { log in
                        LabeledContent(
                            log.scheduleName,
                            value: "\(log.amount) \(log.unit) · " +
                                log.loggedAt.formatted(date: .omitted, time: .shortened)
                        )
                        .swipeActions {
                            Button("Delete", role: .destructive) {
                                Task { await store.deleteSupplementLog(log) }
                            }
                            .accessibilityIdentifier(AccessibilityID.wellnessDeleteSupplementLog)
                        }
                    }
                }
            }
            .navigationTitle("Water & Supplements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.wellnessDone)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let status = store.status {
                    HStack {
                        Text(status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.wellnessStatus)
                        if store.canUndoDeletion {
                            Button("Undo") { Task { await store.undoDeletion() } }
                                .accessibilityIdentifier(AccessibilityID.wellnessUndoDeletion)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                }
            }
            .task { await store.refresh(); restoreSettings() }
        }
    }

    private var cue: RoutineCue? {
        guard !anchorID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do {
            return try RoutineCue(anchorID: anchorID, anchorTime: anchorTime, offsetMinutes: 0)
        } catch {
            return nil
        }
    }

    private func restoreSettings() {
        if let water = store.snapshot.waterRoutine {
            bottleAmount = String(water.bottleAmountMillilitres)
            if let cue = water.cue {
                anchorID = cue.anchorID
                anchorTime = cue.anchorTime
                movedAnchorTime = cue.anchorTime
            }
        }
        if let schedule = store.snapshot.activeSupplementSchedule {
            supplementName = schedule.name
            supplementAmount = schedule.amount
            supplementUnit = schedule.unit
            scheduledTime = Date.routineDate(minuteOfDay: schedule.scheduledMinuteOfDay)
            if let cue = schedule.cue {
                anchorID = cue.anchorID
                anchorTime = cue.anchorTime
                movedAnchorTime = cue.anchorTime
            }
        }
    }
}

private extension Int {
    var formattedRoutineTime: String {
        Date.routineDate(minuteOfDay: self).formatted(date: .omitted, time: .shortened)
    }
}

private extension Date {
    var routineMinuteOfDay: Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: self)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func routineDate(minuteOfDay: Int) -> Date {
        Calendar.current.startOfDay(for: Date())
            .addingTimeInterval(TimeInterval(minuteOfDay * 60))
    }
}
