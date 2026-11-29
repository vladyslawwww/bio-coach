import BioCoachSync
import SwiftUI
import UniformTypeIdentifiers

extension AccessibilityID {
    static let fitatuChoose = "biocoach.health.fitatuChoose"
    static let fitatuDone = "biocoach.health.fitatuDone"
}

/// Standalone SwiftUI surface for selecting, previewing, and importing Fitatu CSV exports.
/// Delegates normalized `.fitatuImport` days to a parent store through `onImport`.
struct FitatuImportView: View {
    typealias ImportHandler = @MainActor ([FitatuDailyNutrition]) async throws -> Void
    typealias UndoHandler = @MainActor ([FitatuDailyNutrition]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: FitatuImportController
    @State private var isPickerPresented = false

    private let onImport: ImportHandler
    private let onUndoLastImport: UndoHandler?

    init(
        defaultTargetCaloriesKcal: Int = 2200,
        defaultTargetProteinGrams: Double = 150,
        initialPreview: FitatuCSVImportResult? = nil,
        onImport: @escaping ImportHandler,
        onUndoLastImport: UndoHandler? = nil
    ) {
        _controller = StateObject(wrappedValue: FitatuImportController(
            defaultTargetCaloriesKcal: defaultTargetCaloriesKcal,
            defaultTargetProteinGrams: defaultTargetProteinGrams,
            initialPreview: initialPreview
        ))
        self.onImport = onImport
        self.onUndoLastImport = onUndoLastImport
    }

    var body: some View {
        Form {
            sourceSection
            errorSection
            statusSection
            previewSections
        }
        .navigationTitle("Import Fitatu CSV")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .accessibilityIdentifier(AccessibilityID.fitatuDone)
            }
        }
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: [.commaSeparatedText, .plainText]
        ) { result in
            Task { await controller.handleFileSelection(result) }
        }
    }

    private var sourceSection: some View {
        Section("Fitatu export file") {
            Text(
                "Export a CSV from Fitatu on your device, then review accepted dates "
                    + "before importing. Works offline and stays local."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Button("Choose Fitatu CSV") {
                isPickerPresented = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.fitatuChoose)
            .disabled(controller.isImporting)

            selectedFileRow
        }
    }

    @ViewBuilder
    private var selectedFileRow: some View {
        if let fileName = controller.selectedFileName {
            LabeledContent("Selected file", value: fileName)
        }
    }

    @ViewBuilder
    private var errorSection: some View {
        if let errorMessage = controller.errorMessage {
            Section("Import issue") {
                Text(errorMessage)
                    .foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        if let statusMessage = controller.statusMessage {
            Section("Status") {
                Text(statusMessage)
                    .foregroundStyle(.secondary)
                undoButton
            }
        }
    }

    @ViewBuilder
    private var undoButton: some View {
        if let onUndoLastImport, !controller.lastImportedDays.isEmpty {
            Button("Undo last import", role: .destructive) {
                Task { await controller.undoLastImport(using: onUndoLastImport) }
            }
            .disabled(controller.isImporting)
        }
    }

    @ViewBuilder
    private var previewSections: some View {
        if let preview = controller.preview {
            FitatuImportPreviewSections(
                preview: preview,
                isImporting: controller.isImporting,
                onConfirm: { Task { await controller.confirmImport(using: onImport) } },
                onClear: { controller.clearPreview() }
            )
        }
    }
}

#Preview("Fitatu CSV Preview") {
    let sampleCSV = """
    Data;Posiłek;Produkt;Kalorie (kcal);Białko (g);Węglowodany (g);Tłuszcze (g)
    28.11.2026;Śniadanie;Owsianka;420,5;24,0;58,5;9,5
    28.11.2026;Obiad;Kurczak z ryżem;780,0;68,5;82,0;18,0
    29.11.2026;Obiad;Błędny wiersz;abc;40;50;10
    """
    let previewResult: FitatuCSVImportResult? = {
        do {
            return try FitatuCSVParser().parse(sampleCSV)
        } catch {
            return nil
        }
    }()

    return NavigationStack {
        FitatuImportView(
            initialPreview: previewResult,
            onImport: { _ in },
            onUndoLastImport: { _ in }
        )
    }
}
