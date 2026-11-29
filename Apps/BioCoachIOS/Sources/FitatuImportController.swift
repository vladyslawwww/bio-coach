import BioCoachSync
import Foundation

@MainActor
final class FitatuImportController: ObservableObject {
    @Published var preview: FitatuCSVImportResult?
    @Published var selectedFileName: String?
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var isImporting = false
    @Published private(set) var lastImportedDays: [FitatuDailyNutrition] = []

    private let parser: FitatuCSVParser
    private let maxFileBytes = 10 * 1024 * 1024

    init(
        defaultTargetCaloriesKcal: Int,
        defaultTargetProteinGrams: Double,
        initialPreview: FitatuCSVImportResult?
    ) {
        parser = FitatuCSVParser(
            defaultTargetCaloriesKcal: defaultTargetCaloriesKcal,
            defaultTargetProteinGrams: defaultTargetProteinGrams
        )
        preview = initialPreview
    }

    func handleFileSelection(_ result: Result<URL, any Error>) {
        errorMessage = nil
        statusMessage = nil
        switch result {
        case let .failure(error):
            errorMessage = "Could not open the selected file: \(error.localizedDescription)"
        case let .success(url):
            loadCSV(from: url)
        }
    }

    func confirmImport(using handler: @escaping @MainActor ([FitatuDailyNutrition]) async throws
        -> Void) async
    {
        guard let preview, !preview.days.isEmpty, !isImporting else {
            return
        }
        isImporting = true
        errorMessage = nil
        defer { isImporting = false }

        do {
            try await handler(preview.days)
            lastImportedDays = preview.days
            let count = preview.days.count
            statusMessage = "Imported \(count) \(count == 1 ? "day" : "days") from Fitatu CSV."
            self.preview = nil
        } catch {
            errorMessage = "Could not save imported nutrition: \(error.localizedDescription)"
        }
    }

    func undoLastImport(using handler: @escaping @MainActor ([FitatuDailyNutrition]) async throws
        -> Void) async
    {
        guard !lastImportedDays.isEmpty, !isImporting else {
            return
        }
        isImporting = true
        errorMessage = nil
        defer { isImporting = false }

        do {
            try await handler(lastImportedDays)
            lastImportedDays = []
            statusMessage = "Undid the last Fitatu CSV import."
        } catch {
            errorMessage = "Could not undo the import: \(error.localizedDescription)"
        }
    }

    func clearPreview() {
        preview = nil
        selectedFileName = nil
        errorMessage = nil
    }

    private func loadCSV(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try Data(contentsOf: url)
            guard data.count <= maxFileBytes else {
                errorMessage = "File exceeds the 10 MB CSV import limit."
                preview = nil
                return
            }
            let parsed = try parser.parse(data: data)
            preview = parsed
            selectedFileName = url.lastPathComponent
            statusMessage = parsed.days.isEmpty
                ? "No valid dates found. Review any rejected rows below."
                : nil
        } catch let parserError as FitatuCSVParserError {
            preview = nil
            errorMessage = parserError.summary
        } catch {
            preview = nil
            errorMessage = "Could not read CSV file: \(error.localizedDescription)"
        }
    }
}
