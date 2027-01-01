import Foundation

/// Walks the workbook's records and collects the first sheet's text cells. Fitatu writes numbers as text.
struct ExcelSheetParser {
    private enum Record {
        static let endOfPart = 0x000A
        static let continuation = 0x003C
        static let sharedStrings = 0x00FC
        static let sharedText = 0x00FD
        static let text = 0x0204
    }

    private static let maxColumns = 256

    private let stream: ExcelBytes
    private var strings: [String] = []
    private var cells: [Int: [Int: String]] = [:]

    init(_ stream: ExcelBytes) {
        self.stream = stream
    }

    func rows() throws -> [[String]] {
        var parser = self
        try parser.parse()
        guard let last = parser.cells.keys.max() else { return [] }
        let width = (parser.cells.values.compactMap { $0.keys.max() }.max() ?? 0) + 1
        return (0 ... last).map { row in
            (0 ..< width).map { parser.cells[row]?[$0] ?? "" }
        }
    }

    private mutating func parse() throws {
        var offset = 0
        var partsEnded = 0
        while offset + 4 <= stream.count {
            let kind = try stream.uint16(offset)
            let body = try stream.slice(offset + 4, stream.uint16(offset + 2))
            offset += 4 + body.count
            if kind == Record.sharedStrings {
                try readSharedStrings(startingWith: body, next: &offset)
            } else if kind == Record.endOfPart {
                partsEnded += 1
                // The first part holds shared data and the second is the first sheet.
                if partsEnded == 2 {
                    return
                }
            } else {
                try readCell(kind, body)
            }
        }
    }

    /// The shared text can run over into the records that follow it.
    private mutating func readSharedStrings(startingWith first: [UInt8], next offset: inout Int) throws {
        var segments = [first]
        while offset + 4 <= stream.count, try stream.uint16(offset) == Record.continuation {
            let more = try stream.slice(offset + 4, stream.uint16(offset + 2))
            segments.append(more)
            offset += 4 + more.count
        }
        var reader = ExcelStringReader(segments: segments)
        strings = try reader.sharedStrings()
    }

    private mutating func readCell(_ kind: Int, _ body: [UInt8]) throws {
        let record = ExcelBytes(body)
        switch kind {
        case Record.sharedText:
            let index = try record.uint32(6)
            guard strings.indices.contains(index) else { throw ExcelWorkbookError.damaged }
            try set(record, strings[index])
        case Record.text:
            var reader = try ExcelStringReader(segments: [record.slice(6, record.count - 6)])
            try set(record, reader.string())
        default:
            break
        }
    }

    private mutating func set(_ record: ExcelBytes, _ text: String) throws {
        let column = try record.uint16(2)
        guard column < Self.maxColumns else { throw ExcelWorkbookError.damaged }
        try cells[record.uint16(0), default: [:]][column] = text
    }
}
