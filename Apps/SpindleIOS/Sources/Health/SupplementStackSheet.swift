import SpindleDomain
import SwiftUI

/// Multi-supplement timed stack checklist with quick presets and 1-tap Take All Due.
struct SupplementStackSheet: View {
    @Bindable var wellness: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss

    @State var showAddForm = false
    @State var newName = ""
    @State var newBrand = ""
    @State var newIngredients = ""
    @State var newAmount = "5"
    @State var newUnit = "g"
    @State var formBeforeScan: [String] = []
    @State var newSlot: SupplementTimingSlot = .morning
    @State var newNotes = ""

    var body: some View {
        let stack = wellness.snapshot.supplements
        let takenIDs = wellness.takenSupplementIDs()
        let dueCount = stack.filter { !takenIDs.contains($0.id) }.count

        NavigationStack {
            SpindleList {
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
            .navigationTitle("Supplements")
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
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
                    Text("\(takenIDs.intersection(Set(stack.map(\.id))).count) of \(stack.count) taken today")
                        .font(.headline)
                    Text(dueCount == 0 ? "All done for today" : "\(dueCount) still due")
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                Spacer()
                if dueCount > 0 {
                    Button("Take all") { Task { _ = await wellness.logDueSupplements() } }
                        .buttonStyle(SpindleSecondaryButtonStyle())
                }
            }
        }
    }
}
