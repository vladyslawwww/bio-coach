import Foundation

/// Walks the workbook's records and collects the first sheet's cells.
struct ExcelSheetParser {
    private enum Record {
        static let endOfPart = 0x000A
        static let continuation = 0x003C
        static let numberList = 0x00BD
        static let sharedStrings = 0x00FC
        static let sharedText = 0x00FD
        static let number = 0x0203
        static let text = 0x0204
        static let compactNumber = 0x027E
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
        case Record.number:
            try set(record, Self.text(record.double(6)))
        case Record.compactNumber:
            try set(record, Self.text(Self.compactNumber(record.uint32(6))))
        case Record.numberList:
            for index in 0 ..< max(0, (record.count - 6) / 6) {
                let value = try Self.compactNumber(record.uint32(6 + index * 6))
                try set(record, Self.text(value), columnOffset: index)
            }
        default:
            break
        }
    }

    private mutating func set(_ record: ExcelBytes, _ text: String, columnOffset: Int = 0) throws {
        let column = try record.uint16(2) + columnOffset
        guard column < Self.maxColumns else { throw ExcelWorkbookError.damaged }
        try cells[record.uint16(0), default: [:]][column] = text
    }

    /// Two flag bits say whether the value is a whole number and whether it was multiplied by 100.
    private static func compactNumber(_ raw: Int) -> Double {
        let value = raw & 2 == 0
            ? Double(bitPattern: UInt64(raw & 0xFFFF_FFFC) << 32)
            : Double(Int32(truncatingIfNeeded: raw) >> 2)
        return raw & 1 == 0 ? value : value / 100
    }

    private static func text(_ number: Double) -> String {
        number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : String(number)
    }
}
