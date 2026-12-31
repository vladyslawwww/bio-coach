import SpindleDomain
import SpindleSync
import SwiftUI

struct FitatuImportPreviewSections: View {
    let preview: FitatuCSVImportResult
    let isImporting: Bool
    let onConfirm: () -> Void
    let onClear: () -> Void

    var body: some View {
        summarySection
        acceptedDaysSection
        rejectedSection
    }

    private var summarySection: some View {
        Section("Preview") {
            LabeledContent("Accepted dates", value: "\(preview.days.count)")
            LabeledContent(
                "Format",
                value: preview.granularity == .itemizedMeals ? "Itemized meals" : "Daily summary"
            )
            if !preview.rejectedRows.isEmpty {
                LabeledContent("Skipped rows", value: "\(preview.rejectedRows.count)")
            }
            if preview.deduplicatedDateCount > 0 {
                LabeledContent("Duplicate dates merged", value: "\(preview.deduplicatedDateCount)")
            }

            Button(importButtonTitle) { onConfirm() }
                .buttonStyle(SpindlePrimaryButtonStyle())
                .disabled(preview.days.isEmpty || isImporting)

            Button("Clear preview", role: .cancel) { onClear() }
                .disabled(isImporting)
        }
    }

    private var acceptedDaysSection: some View {
        Section("Accepted dates") {
            if preview.days.isEmpty {
                Text("No valid nutrition rows found.")
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(preview.days) { entry in
                FitatuDayPreviewRow(entry: entry)
            }
        }
    }

    @ViewBuilder
    private var rejectedSection: some View {
        if !preview.rejectedRows.isEmpty {
            Section("Rejected rows") {
                ForEach(preview.rejectedRows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Line \(row.lineNumber)")
                            .font(.subheadline.weight(.semibold))
                        Text(row.reason.summary)
                            .font(.footnote)
                            .foregroundStyle(SpindlePalette.inkMuted)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var importButtonTitle: String {
        let count = preview.days.count
        return "Import \(count) \(count == 1 ? "day" : "days")"
    }
}

private struct FitatuDayPreviewRow: View {
    let entry: FitatuDailyNutrition

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.id)
                    .font(.headline)
                Spacer()
                Text("\(entry.nutrition.caloriesKcal) kcal")
                    .font(.subheadline.weight(.semibold))
            }
            Text(macroLine)
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            if entry.rowCount > 1 {
                Text("Combined from \(entry.rowCount) rows")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .padding(.vertical, 2)
    }

    private var macroLine: String {
        let protein = formatGrams(entry.nutrition.proteinGrams)
        let carbs = formatGrams(entry.nutrition.carbsGrams)
        let fat = formatGrams(entry.nutrition.fatGrams)
        return "Protein \(protein)g  Carbs \(carbs)g  Fat \(fat)g"
    }

    private func formatGrams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 1)))
    }
}
