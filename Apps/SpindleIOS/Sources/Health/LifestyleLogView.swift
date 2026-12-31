import SpindleDomain
import SpindlePersistence
import SwiftUI

struct LifestyleLogView: View {
    private enum Kind: String, CaseIterable {
        case alcohol = "Alcohol"
        case medication = "Medication"
        case nicotine = "Nicotine"
        case other = "Other substance"
    }

    @State private var kind = Kind.alcohol
    @State private var name = ""
    @State private var amount = ""
    @State private var unit = ""
    @State private var recordedAt = Date.now
    @State private var status: String?
    @State private var isSaving = false
    @State private var savedCount = 0

    private var quantityValue: Double? {
        let cleaned = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let value = Double(cleaned.replacingOccurrences(of: ",", with: ".")), value.isFinite,
            value > 0
        else {
            return nil
        }
        return value
    }

    var body: some View {
        SpindleForm {
            Picker("Type", selection: $kind) {
                ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            TextField("Name (optional)", text: $name)
            TextField("Amount (optional)", text: $amount).keyboardType(.decimalPad)
            TextField("Unit, e.g. servings or mg", text: $unit)
            DatePicker("When", selection: $recordedAt, in: ...Date.now)
            Button("Save entry") { Task { await save() } }
                .disabled(isSaving || (!amount.isEmpty && (quantityValue == nil || unit.isEmpty)))
            if let status {
                Text(status).foregroundStyle(SpindlePalette.inkMuted)
            }
            LifestyleHistorySection(refreshID: savedCount)
        }
        .navigationTitle("Alcohol or medication")
        .navigationBarTitleDisplayMode(.inline)
        .spindleKeyboardDismiss()
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let quantity = try quantityValue.map {
                try CoachHealthRecord.Quantity(
                    value: $0,
                    unit: unit,
                    lowerReference: nil,
                    upperReference: nil
                )
            }
            let record = try CoachHealthRecord(
                id: UUID(),
                category: .lifestyle,
                name: kind.rawValue,
                recordedAt: recordedAt,
                quantity: quantity,
                notes: name.isEmpty ? nil : name
            )
            guard try await CoachHealthRecordRepository.local.replace(
                id: record.id,
                expected: nil,
                with: record
            ) else {
                status = "Could not save your entry."
                return
            }
            status = "Entry saved."
            name = ""
            amount = ""
            unit = ""
            savedCount += 1
        } catch {
            status = "Check the amount and unit and try again."
        }
    }
}
