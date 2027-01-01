import Foundation

/// Reads strings that may run over from one record into the next.
struct ExcelStringReader {
    private let segments: [ExcelBytes]
    private var segment = 0
    private var position = 0

    init(segments: [[UInt8]]) {
        self.segments = segments.map(ExcelBytes.init)
    }

    mutating func sharedStrings() throws -> [String] {
        _ = try take(4)
        let count = try ExcelBytes(take(4)).uint32(0)
        guard count <= segments.reduce(0, { $0 + $1.count }) else { throw ExcelWorkbookError.damaged }
        return try (0 ..< count).map { _ in try string() }
    }

    mutating func string() throws -> String {
        var remaining = try ExcelBytes(take(2)).uint16(0)
        let flags = try take(1)[0]
        let formatRuns = try flags & 8 == 0 ? 0 : ExcelBytes(take(2)).uint16(0)
        let phonetic = try flags & 4 == 0 ? 0 : ExcelBytes(take(4)).uint32(0)
        var isWide = flags & 1 == 1
        var units: [UInt16] = []
        while remaining > 0 {
            if position == segments[segment].count {
                try nextSegment()
                // A continued string states its character width again.
                isWide = try take(1)[0] & 1 == 1
            }
            let width = isWide ? 2 : 1
            let fitting = min(remaining, (segments[segment].count - position) / width)
            guard fitting > 0 else { throw ExcelWorkbookError.damaged }
            let bytes = try take(fitting * width)
            units += isWide
                ? stride(from: 0, to: bytes.count, by: 2)
                .map { UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8 }
                : bytes.map(UInt16.init)
            remaining -= fitting
        }
        _ = try take(formatRuns * 4)
        _ = try take(phonetic)
        return String(decoding: units, as: UTF16.self)
    }

    private mutating func nextSegment() throws {
        guard segment + 1 < segments.count else { throw ExcelWorkbookError.damaged }
        segment += 1
        position = 0
    }

    private mutating func take(_ length: Int) throws -> [UInt8] {
        var taken: [UInt8] = []
        while taken.count < length {
            if position == segments[segment].count {
                try nextSegment()
            }
            let part = min(length - taken.count, segments[segment].count - position)
            taken += try segments[segment].slice(position, part)
            position += part
        }
        return taken
    }
}
