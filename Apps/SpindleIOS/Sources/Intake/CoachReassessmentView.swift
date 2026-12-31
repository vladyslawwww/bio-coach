import SpindleDomain
import SpindlePersistence
import SwiftUI

struct CoachReassessmentView: View {
    enum Change: String, CaseIterable {
        case goals = "Goals"
        case work = "Work or schedule"
        case recovery = "Injury or recovery"
        case lifestyle = "Lifestyle or travel"
    }

    let goals: ProgressGoalStore
    let routine: DailyRoutineStore
    /// Nil until Coach has a key.
    let onDeepDive: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State var reason = Change.goals
    @State var notes = ""
    @State var workoutTarget: Int?
    @State var cadence = 14
    @State var weightTarget = ""
    @State var status: String?
    @State var records: [CoachHealthRecord] = []
    @State var isSaving = false

    var body: some View {
        NavigationStack {
            SpindleForm {
                Picker("What changed?", selection: $reason) {
                    ForEach(Change.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Weekly workout goal", selection: $workoutTarget) {
                    Text("No goal").tag(nil as Int?)
                    ForEach(1 ... 7, id: \.self) { Text("\($0) days").tag(Optional($0)) }
                }
                TextField("Weight change (kg per week, optional)", text: $weightTarget)
                    .keyboardType(.numbersAndPunctuation)
                Picker("Measurement cadence", selection: $cadence) {
                    ForEach(Set([7, 14, 21, 30, cadence]).sorted(), id: \.self) { Text("\($0) days").tag($0) }
                }
                TextField("Approach or notes", text: $notes, axis: .vertical)
                Button("Save reassessment") { Task { await save() } }
                    .disabled(isSaving)
                if let onDeepDive {
                    Button("Deep-dive with Coach", action: onDeepDive)
                }
                if let status {
                    Text(status).foregroundStyle(SpindlePalette.inkMuted)
                }
                if !records.isEmpty {
                    history
                }
            }
            .navigationTitle("Reassess goals and approach")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                await goals.refresh()
                await routine.refresh()
                workoutTarget = goals.current.workoutDaysPerWeek
                cadence = routine.archive.config.measurementCadenceDays
                if let target = goals.current.weightChangeKgPerWeek {
                    weightTarget = String(target)
                }
                await refreshHistory()
            }
        }
    }

    private var history: some View {
        Section("Past reassessments") {
            ForEach(records) { record in
                VStack(alignment: .leading) {
                    Text(record.name)
                    Text(record.recordedAt, style: .date).font(.footnote)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { Task { await delete(record) } }
                }
            }
        }
    }
}
