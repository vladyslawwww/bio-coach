import BioCoachSync
import Foundation
import SwiftUI

@MainActor
final class FitatuImportController: ObservableObject {
    @Published var preview: FitatuCSVImportResult?
    @Published var selectedFileName: String?
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var isImporting = false
    @Published private(set) var lastImportedDays: [FitatuDailyNutrition] = []

    private let parser: FitatuCSVParser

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

    func handleFileSelection(_ result: Result<URL, any Error>) async {
        clearPreview()
        statusMessage = nil
        switch result {
        case let .failure(error):
            errorMessage = "Could not open the selected file: \(error.localizedDescription)"
        case let .success(url):
            await loadCSV(from: url)
        }
    }

    func confirmImport(
        using handler: @escaping @MainActor ([FitatuDailyNutrition]) async throws -> Void
    ) async {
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

    func undoLastImport(
        using handler: @escaping @MainActor ([FitatuDailyNutrition]) async throws -> Void
    ) async {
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

    private func loadCSV(from url: URL) async {
        isImporting = true
        defer { isImporting = false }
        let parser = parser
        do {
            let parsed = try await Task.detached {
                try FitatuFileReader.readCSV(from: url, parser: parser)
            }.value
            preview = parsed
            selectedFileName = url.lastPathComponent
            statusMessage = parsed.days.isEmpty ? "No valid dates found. Review the rejected rows." : nil
        } catch let parserError as FitatuCSVParserError {
            errorMessage = parserError.summary
        } catch FitatuFileReader.FileReadError.exceedsSizeLimit {
            errorMessage = "File exceeds the 10 MB CSV import limit."
        } catch {
            errorMessage = "Could not read the CSV file."
        }
    }
}

private enum FitatuFileReader {
    enum FileReadError: Error {
        case exceedsSizeLimit
    }

    static func readCSV(
        from url: URL,
        parser: FitatuCSVParser
    ) throws -> FitatuCSVImportResult {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let maxFileBytes = 10 * 1024 * 1024
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= maxFileBytes else {
            throw FileReadError.exceedsSizeLimit
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count <= maxFileBytes else {
            throw FileReadError.exceedsSizeLimit
        }
        return try parser.parse(data: data)
    }
}
