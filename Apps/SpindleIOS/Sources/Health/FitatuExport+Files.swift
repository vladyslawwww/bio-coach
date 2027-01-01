import Foundation
import SpindleDomain
import SpindleSync

extension FitatuExport {
    private static let maxBytes = 10 * 1024 * 1024

    /// Reads the files one after another, so a food in two of them stays one food.
    init(files: [URL], known: [Food], calendar: Calendar) throws {
        var merged = Self.empty
        for file in files {
            let isScoped = file.startAccessingSecurityScopedResource()
            defer {
                if isScoped {
                    file.stopAccessingSecurityScopedResource()
                }
            }
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.maxBytes else { throw FitatuExportError.unreadable }
            try merged.append(Self(
                workbook: Data(contentsOf: file), known: known + merged.foods, calendar: calendar
            ), calendar: calendar)
        }
        self = merged
    }
}
