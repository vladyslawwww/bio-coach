import BioCoachPersistence
import Foundation

extension PortableBackupViewModel {
    func persistPending(_ data: Data) throws {
        try FileManager.default.createDirectory(
            at: pendingFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(
            to: pendingFile,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    func removePending() throws {
        if FileManager.default.fileExists(atPath: pendingFile.path) {
            try FileManager.default.removeItem(at: pendingFile)
        }
    }

    func readLimitedData(from url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        var data = Data()
        while data.count <= PortableBackup.maximumBytes {
            let remaining = PortableBackup.maximumBytes + 1 - data.count
            guard let chunk = try handle.read(upToCount: min(64 * 1024, remaining)), !chunk.isEmpty else {
                break
            }
            data.append(chunk)
        }
        try handle.close()
        guard data.count <= PortableBackup.maximumBytes else { throw PortableBackupError.tooLarge }
        return data
    }
}
