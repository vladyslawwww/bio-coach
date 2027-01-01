import SpindleDomain
import SpindleSync
import SwiftUI
import UniformTypeIdentifiers

/// Brings past food over from Fitatu's Excel exports: every item with its own numbers.
struct FitatuImportView: View {
    @Bindable var health: HealthStore
    @State private var isPickerPresented = false
    @State private var isBusy = false
    @State private var export: FitatuExport?
    @State private var problem: String?

    var body: some View {
        SpindleForm {
            if let receipt = health.lastFoodImport {
                finishedSection(receipt.added, skippedDays: receipt.skippedDays)
            }
            if let export {
                previewSection(export)
            } else {
                chooseSection
            }
            if let problem {
                Text(problem).foregroundStyle(SpindlePalette.ink)
            }
        }
        .navigationTitle("Import from Fitatu")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: [UTType(filenameExtension: "xls") ?? .spreadsheet],
            allowsMultipleSelection: true
        ) { result in
            run {
                let files = try result.get()
                let known = try await health.foodRepository?.foods() ?? []
                let calendar = health.calendar
                export = try await Task.detached {
                    try FitatuExport(files: files, known: known, calendar: calendar)
                }.value
            }
        }
    }

    private var chooseSection: some View {
        Section {
            Button(isBusy ? "Reading…" : "Choose files") { isPickerPresented = true }
                .disabled(isBusy)
        } footer: {
            Text("Export your diary in Fitatu and save the Excel files. You can pick several at once.")
        }
    }

    private func previewSection(_ export: FitatuExport) -> some View {
        Section("Found in the file") {
            LabeledContent("Days", value: dayCount(export.entries).formatted())
            LabeledContent("Logged items", value: export.entries.count.formatted())
            LabeledContent("New foods", value: export.foods.count.formatted())
            if export.skippedItems > 0 {
                LabeledContent("Items that could not be read", value: export.skippedItems.formatted())
            }
            Button(isBusy ? "Importing…" : "Import") {
                run {
                    try await health.importFitatu(export)
                    self.export = nil
                }
            }
            .disabled(isBusy || export.entries.isEmpty)
            Button("Cancel", role: .cancel) { self.export = nil }
                .disabled(isBusy)
        }
    }

    private func finishedSection(_ added: [FoodEntry], skippedDays: Int) -> some View {
        Section("Imported") {
            LabeledContent("Days", value: dayCount(added).formatted())
            LabeledContent("Logged items", value: added.count.formatted())
            if skippedDays > 0 {
                LabeledContent("Days kept as logged here", value: skippedDays.formatted())
            }
            Button("Undo import", role: .destructive) {
                run { try await health.undoFoodImport() }
            }
            .disabled(isBusy)
        }
    }

    private func dayCount(_ entries: [FoodEntry]) -> Int {
        Set(entries.map { health.calendar.startOfDay(for: $0.loggedAt) }).count
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        isBusy = true
        problem = nil
        Task {
            do {
                try await work()
            } catch is FitatuExportError {
                problem = "This is not a Fitatu Excel export, or the file is damaged. Nothing changed."
            } catch {
                problem = "That did not work. Nothing changed. \(error.localizedDescription)"
            }
            isBusy = false
        }
    }
}
