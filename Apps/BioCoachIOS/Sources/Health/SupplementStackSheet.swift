import BioCoachDomain
import SwiftUI

/// Multi-supplement timed stack checklist with quick presets and 1-tap Take All Due.
struct SupplementStackSheet: View {
    @Bindable var wellness: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss

    @State var showAddForm = false
    @State var newName = ""
    @State var newAmount = "5"
    @State var newUnit = "g"
    @State var newSlot: SupplementTimingSlot = .morning
    @State var newNotes = ""

    var body: some View {
        let stack = wellness.snapshot.allSupplements
        let takenIDs = wellness.todayTakenSupplementIDs()
        let dueCount = stack.filter { !takenIDs.contains($0.id) }.count

        NavigationStack {
            List {
                if !stack.isEmpty {
                    summaryRow(stack: stack, takenIDs: takenIDs, dueCount: dueCount)
                    ForEach(SupplementTimingSlot.allCases) { slot in
                        let items = stack.filter { $0.timingSlot == slot }
                        if !items.isEmpty {
                            Section {
                                ForEach(items) { item in
                                    supplementRow(item: item, taken: takenIDs.contains(item.id))
                                }
                            } header: {
                                Label(slot.displayName, systemImage: slot.systemImage)
                            }
                        }
                    }
                }
                quickPresetsSection
                if showAddForm {
                    customAddSection
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Supplement Stack")
            .navigationBarTitleDisplayMode(.inline)
            .bioKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showAddForm ? "Close" : "Custom") { showAddForm.toggle() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func summaryRow(
        stack: [SupplementSchedule],
        takenIDs: Set<UUID>,
        dueCount: Int
    ) -> some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(takenIDs.intersection(Set(stack.map(\.id))).count) / \(stack.count) taken today")
                        .font(.headline)
                    Text(dueCount == 0 ? "All done for today" : "\(dueCount) still due")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if dueCount > 0 {
                    Button("Take All Due") { Task { _ = await wellness.logAllDueSupplements() } }
                        .buttonStyle(.borderedProminent)
                        .tint(BioColor.consistency)
                }
            }
        }
    }

    private func supplementRow(item: SupplementSchedule, taken: Bool) -> some View {
        HStack(spacing: BioSpacing.sm) {
            Button { Task { await toggleSupplement(item: item, currentlyTaken: taken) } } label: {
                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(taken ? BioColor.longevity : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(taken, color: .secondary)
                Text("\(item.amount) \(item.unit)\(item.notes.map { " · \($0)" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { _ = await wellness.deleteSupplementStackItem(id: item.id) }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}
