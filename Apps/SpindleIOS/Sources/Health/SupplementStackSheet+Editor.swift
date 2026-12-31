import SpindleDomain
import SwiftUI

extension SupplementStackSheet {
    struct QuickPreset: Identifiable {
        let id: String
        let name: String
        let amount: String
        let unit: String
        let slot: SupplementTimingSlot
    }

    static let defaultPresets: [QuickPreset] = [
        QuickPreset(id: "creatine", name: "Creatine", amount: "5", unit: "g", slot: .morning),
        QuickPreset(id: "vitd", name: "Vitamin D3", amount: "4000", unit: "IU", slot: .morning),
        QuickPreset(id: "omega", name: "Omega-3", amount: "2", unit: "g", slot: .withMeal),
        QuickPreset(id: "electrolytes", name: "Electrolytes", amount: "1", unit: "packet", slot: .preWorkout),
        QuickPreset(id: "magnesium", name: "Magnesium", amount: "400", unit: "mg", slot: .evening),
    ]

    @ViewBuilder
    var quickPresetsSection: some View {
        let existingNames = Set(wellness.snapshot.allSupplements.map { $0.name.lowercased() })
        let available = Self.defaultPresets.filter { !existingNames.contains($0.name.lowercased()) }
        if !available.isEmpty {
            Section("Quick add to stack") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(available) { preset in
                            Button("+ \(preset.name) \(preset.amount)\(preset.unit)") { addPreset(preset) }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(SpindlePalette.surfaceSunken, in: Capsule())
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    var customAddSection: some View {
        Section("Add custom supplement") {
            TextField("Name (e.g. Multivitamin)", text: $newName)
            TextField("Brand (optional)", text: $newBrand)
            TextField(
                "Ingredients and amounts per serving, one per line",
                text: $newIngredients,
                axis: .vertical
            )
            .lineLimit(2 ... 5)
            HStack {
                TextField("Dose", text: $newAmount).keyboardType(.decimalPad)
                TextField("Unit (g, mg, IU)", text: $newUnit)
            }
            Picker("Timing", selection: $newSlot) {
                ForEach(SupplementTimingSlot.allCases) { slot in Text(slot.displayName).tag(slot) }
            }
            TextField("Notes (optional)", text: $newNotes)
            Button("Save to stack") { saveCustom() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpindlePalette.ink)
                .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    func toggleSupplement(item: SupplementSchedule, currentlyTaken: Bool) async {
        if currentlyTaken {
            let todayLog = wellness.snapshot.supplementLogs.last {
                $0.scheduleID == item.id && Calendar.current.isDateInToday($0.loggedAt)
            }
            if let todayLog {
                await wellness.deleteSupplementLog(todayLog)
            }
        } else {
            _ = await wellness.logSupplementItem(id: item.id)
        }
    }

    private func addPreset(_ preset: QuickPreset) {
        do {
            let schedule = try SupplementSchedule(
                name: preset.name,
                amount: preset.amount,
                unit: preset.unit,
                scheduledMinuteOfDay: preset.slot.defaultMinuteOfDay,
                timingSlot: preset.slot
            )
            Task { _ = await wellness.saveSupplementStackItem(schedule) }
        } catch {}
    }

    private func saveCustom() {
        do {
            let schedule = try SupplementSchedule(
                name: newName,
                amount: newAmount,
                unit: newUnit,
                scheduledMinuteOfDay: newSlot.defaultMinuteOfDay,
                timingSlot: newSlot,
                notes: newNotes,
                productLabel: SupplementProductLabel(
                    brand: newBrand,
                    ingredients: newIngredients.split(whereSeparator: \.isNewline).map(String.init)
                )
            )
            Task {
                if await wellness.saveSupplementStackItem(schedule) {
                    newName = ""
                    newBrand = ""
                    newIngredients = ""
                    newNotes = ""
                    showAddForm = false
                }
            }
        } catch {}
    }
}
