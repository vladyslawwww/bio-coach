import Foundation

enum ExcelWorkbookError: Error, Equatable {
    case notAWorkbook
    case damaged
}

/// Reads the text on the first sheet of an Excel 97 to 2003 (`.xls`) file.
enum ExcelWorkbookReader {
    static func rows(in data: Data) throws -> [[Int: String]] {
        let workbook = try CompoundFile(ExcelBytes(Array(data))).stream(named: "Workbook")
        return try ExcelSheetParser(workbook).rows()
    }
}

/// Little-endian reads that fail instead of crashing on a damaged file.
struct ExcelBytes {
    let bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    var count: Int {
        bytes.count
    }

    func slice(_ offset: Int, _ length: Int) throws -> [UInt8] {
        guard offset >= 0, length >= 0, offset <= count, length <= count - offset else {
            throw ExcelWorkbookError.damaged
        }
        return Array(bytes[offset ..< offset + length])
    }

    func uint16(_ offset: Int) throws -> Int {
        try slice(offset, 2).reversed().reduce(0) { $0 << 8 | Int($1) }
    }

    func uint32(_ offset: Int) throws -> Int {
        try slice(offset, 4).reversed().reduce(0) { $0 << 8 | Int($1) }
    }
}

/// The container around the workbook: a small file system of linked sectors.
private struct CompoundFile {
    private static let signature: [UInt8] = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]
    private static let firstSpecialSector = 0xFFFF_FFF0

    private let file: ExcelBytes
    private let sectorSize: Int
    private let table: [Int]

    init(_ file: ExcelBytes) throws {
        guard file.count >= 512, try file.slice(0, 8) == Self.signature else {
            throw ExcelWorkbookError.notAWorkbook
        }
        let shift = try file.uint16(30)
        guard shift == 9 else { throw ExcelWorkbookError.damaged }
        self.file = file
        sectorSize = 1 << shift
        table = try Self.sectorTable(file, sectorSize: sectorSize)
    }

    func stream(named name: String) throws -> ExcelBytes {
        let directory = try ExcelBytes(chain(from: file.uint32(48)))
        for entry in stride(from: 0, to: directory.count, by: 128) {
            let nameLength = try directory.uint16(entry + 64)
            guard nameLength == (name.utf16.count + 1) * 2 else { continue }
            let found = try String(
                bytes: directory.slice(entry, nameLength - 2),
                encoding: .utf16LittleEndian
            )
            guard found == name else { continue }
            let content = try ExcelBytes(chain(from: directory.uint32(entry + 116)))
            return try ExcelBytes(content.slice(0, directory.uint32(entry + 120)))
        }
        throw ExcelWorkbookError.notAWorkbook
    }

    /// The header lists 109 table sectors, enough for 6 MB.
    private static func sectorTable(_ file: ExcelBytes, sectorSize: Int) throws -> [Int] {
        try (0 ..< 109).map { try file.uint32(76 + $0 * 4) }.filter { $0 < firstSpecialSector }
            .flatMap { sector in
                let bytes = try ExcelBytes(file.slice((sector + 1) * sectorSize, sectorSize))
                return try stride(from: 0, to: sectorSize, by: 4).map(bytes.uint32)
            }
    }

    private func chain(from start: Int) throws -> [UInt8] {
        try Self.follow(start, in: table).flatMap { try file.slice(($0 + 1) * sectorSize, sectorSize) }
    }

    private static func follow(_ start: Int, in table: [Int]) throws -> [Int] {
        var sectors: [Int] = []
        var next = start
        while next < firstSpecialSector {
            guard table.indices.contains(next), sectors.count < table.count else {
                throw ExcelWorkbookError.damaged
            }
            sectors.append(next)
            next = table[next]
        }
        return sectors
    }
}
