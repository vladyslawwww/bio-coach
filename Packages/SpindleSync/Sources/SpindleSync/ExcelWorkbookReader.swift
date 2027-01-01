import Foundation

enum ExcelWorkbookError: Error, Equatable {
    case notAWorkbook
    case damaged
}

/// Reads the text and numbers on the first sheet of an Excel 97 to 2003 (`.xls`) file.
enum ExcelWorkbookReader {
    static func rows(in data: Data) throws -> [[String]] {
        let workbook = try CompoundFile(ExcelBytes(Array(data))).stream(named: ["Workbook", "Book"])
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

    func double(_ offset: Int) throws -> Double {
        try Double(bitPattern: slice(offset, 8).reversed().reduce(0) { $0 << 8 | UInt64($1) })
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
        guard shift == 9 || shift == 12 else { throw ExcelWorkbookError.damaged }
        self.file = file
        sectorSize = 1 << shift
        table = try Self.sectorTable(file, sectorSize: sectorSize)
    }

    func stream(named names: [String]) throws -> ExcelBytes {
        let directory = try ExcelBytes(chain(from: file.uint32(48)))
        let entries = stride(from: 0, to: directory.count - 127, by: 128)
        guard let root = entries.first(where: { $0 == 0 }) else { throw ExcelWorkbookError.damaged }
        for entry in entries {
            let nameLength = try directory.uint16(entry + 64)
            guard nameLength >= 2, nameLength <= 64 else { continue }
            let name = try String(bytes: directory.slice(entry, nameLength - 2), encoding: .utf16LittleEndian)
            guard let name, names.contains(name) else { continue }
            let start = try directory.uint32(entry + 116)
            let size = try directory.uint32(entry + 120)
            let isSmall = try size < file.uint32(56)
            let content = try isSmall
                ? smallChain(from: start, in: chain(from: directory.uint32(root + 116)))
                : chain(from: start)
            return try ExcelBytes(ExcelBytes(content).slice(0, size))
        }
        throw ExcelWorkbookError.notAWorkbook
    }

    private static func sectorTable(_ file: ExcelBytes, sectorSize: Int) throws -> [Int] {
        var tableSectors = try (0 ..< 109).map { try file.uint32(76 + $0 * 4) }
        var next = try file.uint32(68)
        let extra = try file.uint32(72)
        guard extra <= file.count / sectorSize else { throw ExcelWorkbookError.damaged }
        for _ in 0 ..< extra {
            let offset = (next + 1) * sectorSize
            tableSectors += try stride(from: 0, to: sectorSize - 4, by: 4)
                .map { try file.uint32(offset + $0) }
            next = try file.uint32(offset + sectorSize - 4)
        }
        return try tableSectors.filter { $0 < firstSpecialSector }.flatMap { sector in
            let bytes = try ExcelBytes(file.slice((sector + 1) * sectorSize, sectorSize))
            return try stride(from: 0, to: sectorSize, by: 4).map(bytes.uint32)
        }
    }

    private func chain(from start: Int) throws -> [UInt8] {
        try Self.follow(start, in: table).flatMap { try file.slice(($0 + 1) * sectorSize, sectorSize) }
    }

    /// Streams under the cutoff live in 64-byte pieces of one shared stream.
    private func smallChain(from start: Int, in container: [UInt8]) throws -> [UInt8] {
        let bytes = try ExcelBytes(chain(from: file.uint32(60)))
        let smallTable = try stride(from: 0, to: bytes.count, by: 4).map(bytes.uint32)
        let content = ExcelBytes(container)
        return try Self.follow(start, in: smallTable).flatMap { try content.slice($0 * 64, 64) }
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
