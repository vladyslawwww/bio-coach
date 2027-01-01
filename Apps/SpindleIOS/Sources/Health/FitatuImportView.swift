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
    @State private var message: String?

    var body: some View {
        SpindleForm {
            // A preview counts on the foods already here, so the last import cannot be undone under it.
            if let export {
                previewSection(export)
            } else {
                if let receipt = health.lastFoodImport {
                    FitatuImportedSection(health: health, receipt: receipt, isBusy: isBusy) {
                        run { message = try await health.undoFoodImport() }
                    }
                }
                chooseSection
            }
            if let message {
                Text(message).foregroundStyle(SpindlePalette.ink)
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
            LabeledContent("Days", value: health.dayCount(export.entries).formatted())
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

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        isBusy = true
        message = nil
        Task {
            do {
                try await work()
            } catch is FitatuExportError {
                message = "This is not a Fitatu Excel export, or the file is damaged. Nothing changed."
            } catch {
                message = "That did not work. Nothing changed. \(error.localizedDescription)"
            }
            isBusy = false
        }
    }
}
