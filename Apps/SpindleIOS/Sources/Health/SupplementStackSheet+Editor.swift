import SpindleDomain
import SpindleVision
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
        let existingNames = Set(wellness.snapshot.supplements.map { $0.name.lowercased() })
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
            LabelScanButton(
                title: "Scan the label", onStart: { formBeforeScan = formText }, onScan: fill
            )
            TextField("Name (e.g. Multivitamin)", text: $newName)
            TextField("Brand (optional)", text: $newBrand)
            TextField(
                "Ingredients and amounts per serving, one per line",
                text: $newIngredients,
                axis: .vertical
            )
            .lineLimit(2 ... 5)
            LabeledContent("Dose") {
                TextField("5", text: $newAmount)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Dose")
            }
            LabeledContent("Unit") {
                TextField("g, mg, µg or IU", text: $newUnit)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Unit")
            }
            Picker("Timing", selection: $newSlot) {
                ForEach(SupplementTimingSlot.allCases) { slot in Text(slot.displayName).tag(slot) }
            }
            TextField("Notes (optional)", text: $newNotes)
            Button("Save to stack") { saveCustom() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpindlePalette.ink)
                .disabled([newName, newAmount, newUnit].contains {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                })
        }
    }

    private var formText: [String] {
        [newName, newBrand, newIngredients, newAmount, newUnit]
    }

    /// Replaces the form with what the label says. A dose it does not state stays empty, never the previous
    /// one.
    private func fill(from scan: LabelScan) -> String {
        guard formText == formBeforeScan else {
            return "You changed the form during the scan, so nothing was filled in. Scan again to replace it."
        }
        guard let label = SupplementLabel(scan) else {
            return "No supplement name found. Photograph the front of the pack, or type it in."
        }
        newName = label.name ?? ""
        newBrand = label.brand ?? ""
        newIngredients = label.ingredients.joined(separator: "\n")
        newAmount = label.amount ?? ""
        newUnit = label.unit ?? ""
        return label.amount == nil
            ? "The dose is not clear on this side. Type it in, or scan the back."
            : "Check the dose against the label before you save."
    }

    func toggleSupplement(item: SupplementSchedule, currentlyTaken: Bool) async {
        if currentlyTaken {
            let todayLog = wellness.snapshot.supplementLogs.last {
                $0.scheduleID == item.id && Calendar.current.isDateInToday($0.loggedAt)
            }
            if let todayLog {
                await wellness.deleteSupplementLog(id: todayLog.id)
            }
        } else {
            _ = await wellness.logSupplement(id: item.id)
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
            Task { _ = await wellness.saveSupplement(schedule) }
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
                if await wellness.saveSupplement(schedule) {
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
