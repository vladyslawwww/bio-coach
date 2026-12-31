import Foundation

enum GzipDecoder {
    private static let headerLength = 10
    private static let trailerLength = 8

    /// Inflates a single-member gzip file. Callers verify the file's checksum first.
    static func decode(_ data: Data) throws -> Data {
        let bytes = Data(data)
        guard bytes.count > headerLength + trailerLength, bytes.starts(with: [0x1F, 0x8B, 0x08]) else {
            throw VoiceInputError.corruptedDownload
        }
        let start = try payloadStart(bytes)
        let payload = bytes[start ..< (bytes.count - trailerLength)]
        do {
            return try (Data(payload) as NSData).decompressed(using: .zlib) as Data
        } catch {
            throw VoiceInputError.corruptedDownload
        }
    }

    private static func payloadStart(_ bytes: Data) throws -> Int {
        let flags = bytes[3]
        var offset = headerLength
        if flags & 0x04 != 0 {
            offset += 2 + Int(bytes[offset]) + Int(bytes[offset + 1]) << 8
        }
        for stringFlag: UInt8 in [0x08, 0x10] where flags & stringFlag != 0 {
            guard offset < bytes.count, let end = bytes[offset...].firstIndex(of: 0) else {
                throw VoiceInputError.corruptedDownload
            }
            offset = end + 1
        }
        if flags & 0x02 != 0 {
            offset += 2
        }
        guard offset < bytes.count - trailerLength else { throw VoiceInputError.corruptedDownload }
        return offset
    }
}
