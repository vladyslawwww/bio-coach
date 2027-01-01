public import Foundation
import SQLite3

/// Everything Spindle keeps on this device, in one file. API keys stay in the Keychain and are left out.
public struct AppBackup: Codable, Equatable, Sendable {
    public let createdAt: Date
    let files: [String: File]

    struct File: Codable, Equatable {
        let data: Data
        /// Unreadable while the phone is locked.
        let locksWithDevice: Bool
        /// Left out of iCloud and computer backups, as progress photos are.
        let staysOnDevice: Bool
    }

    let settings: Data
}

public enum AppBackupError: Error, Equatable, Sendable {
    case notABackup
    case databaseCopyFailed
}

/// Saves and restores the whole app. A restore waits for the next launch, before any store opens its files.
public struct AppBackupStore: Sendable {
    private static let dataFolder = "Spindle"
    private static let database = "default.store"
    private static let pendingFile = "pending-restore.spindlebackup"
    private static let settingPrefixes = ["spindle.", "coach.", "analytics.", "health.", "voice."]

    private let root: URL
    private let settingsDomain: String

    public init(root: URL = .applicationSupportDirectory, settingsDomain: String) {
        self.root = root
        self.settingsDomain = settingsDomain
    }

    public func export(at date: Date) throws -> Data {
        var files = try readDataFolder()
        files[Self.database] = try copyDatabase().map {
            AppBackup.File(data: $0, locksWithDevice: false, staysOnDevice: false)
        }
        let settings = (UserDefaults.standard.persistentDomain(forName: settingsDomain) ?? [:])
            .filter { Self.isAppSetting($0.key) }
        let backup = try AppBackup(
            createdAt: date,
            files: files,
            settings: PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
        )
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(backup)
    }

    public func read(_ data: Data) throws -> AppBackup {
        let backup: AppBackup
        do {
            backup = try PropertyListDecoder().decode(AppBackup.self, from: data)
            _ = try Self.decodeSettings(backup.settings)
        } catch {
            throw AppBackupError.notABackup
        }
        guard backup.files.keys.allSatisfy(Self.isAllowedPath) else { throw AppBackupError.notABackup }
        return backup
    }

    /// Keeps the backup aside for `applyPendingRestore` on the next launch.
    public func prepareRestore(_ data: Data) throws {
        _ = try read(data)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try data.write(to: pendingRestore, options: .atomic)
    }

    /// True from `prepareRestore` until the restore has finished. Anything logged meanwhile would be lost.
    public var hasPendingRestore: Bool {
        FileManager.default.fileExists(atPath: pendingRestore.path)
    }

    public func cancelRestore() throws {
        try FileManager.default.removeItem(at: pendingRestore)
    }

    /// Replaces all data with a prepared backup. Returns false when there is none.
    public func applyPendingRestore() throws -> Bool {
        let manager = FileManager.default
        guard hasPendingRestore else { return false }
        let backup = try read(Data(contentsOf: pendingRestore))
        let staging = root.appending(path: "restoring")
        if manager.fileExists(atPath: staging.path) {
            try manager.removeItem(at: staging)
        }
        try manager.createDirectory(
            at: staging.appending(path: Self.dataFolder),
            withIntermediateDirectories: true
        )
        for (path, content) in backup.files {
            let file = staging.appending(path: path)
            try manager.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Self.write(content, to: file)
        }
        let replaced = [Self.dataFolder] + ["", "-wal", "-shm"].map { Self.database + $0 }
        for name in replaced where manager.fileExists(atPath: root.appending(path: name).path) {
            try manager.removeItem(at: root.appending(path: name))
        }
        for name in try manager.contentsOfDirectory(atPath: staging.path) {
            try manager.moveItem(at: staging.appending(path: name), to: root.appending(path: name))
        }
        try restoreSettings(backup.settings)
        try manager.removeItem(at: staging)
        try manager.removeItem(at: pendingRestore)
        return true
    }

    private var pendingRestore: URL {
        root.appending(path: Self.pendingFile)
    }

    private func readDataFolder() throws -> [String: AppBackup.File] {
        let folder = root.appending(path: Self.dataFolder)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [:] }
        var files: [String: AppBackup.File] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
            let file = folder.appending(path: path)
            let values = try file.resourceValues(forKeys: [
                .isRegularFileKey, .fileProtectionKey, .isExcludedFromBackupKey,
            ])
            guard values.isRegularFile == true else { continue }
            files["\(Self.dataFolder)/\(path)"] = try AppBackup.File(
                data: Data(contentsOf: file),
                locksWithDevice: values.fileProtection == .complete,
                staysOnDevice: values.isExcludedFromBackup == true
            )
        }
        return files
    }

    private static func write(_ content: AppBackup.File, to file: URL) throws {
        var options: Data.WritingOptions = []
        #if os(iOS)
            if content.locksWithDevice {
                options = .completeFileProtection
            }
        #endif
        try content.data.write(to: file, options: options)
        var values = URLResourceValues()
        values.isExcludedFromBackup = content.staysOnDevice
        var file = file
        try file.setResourceValues(values)
    }

    /// Copies the open database through SQLite, so changes still in its journal are included.
    private func copyDatabase() throws -> Data? {
        let source = root.appending(path: Self.database)
        guard FileManager.default.fileExists(atPath: source.path) else { return nil }
        let copy = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            do { try FileManager.default.removeItem(at: copy) } catch {
                // The system clears the temporary folder.
            }
        }
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        let quotedPath = copy.path.replacingOccurrences(of: "'", with: "''")
        guard
            sqlite3_open_v2(source.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
            sqlite3_busy_timeout(database, 5000) == SQLITE_OK,
            sqlite3_exec(database, "VACUUM INTO '\(quotedPath)'", nil, nil, nil) == SQLITE_OK
        else { throw AppBackupError.databaseCopyFailed }
        return try Data(contentsOf: copy)
    }

    private func restoreSettings(_ data: Data) throws {
        let current = UserDefaults.standard.persistentDomain(forName: settingsDomain) ?? [:]
        let restored = try Self.decodeSettings(data).filter { Self.isAppSetting($0.key) }
        let kept = current.filter { !Self.isAppSetting($0.key) }
        UserDefaults.standard.setPersistentDomain(
            kept.merging(restored) { _, new in new },
            forName: settingsDomain
        )
    }

    private static func decodeSettings(_ data: Data) throws -> [String: Any] {
        guard
            let settings = try PropertyListSerialization.propertyList(from: data, format: nil)
            as? [String: Any]
        else { throw AppBackupError.notABackup }
        return settings
    }

    private static func isAppSetting(_ key: String) -> Bool {
        settingPrefixes.contains(where: key.hasPrefix)
    }

    private static func isAllowedPath(_ path: String) -> Bool {
        path == database
            || path.hasPrefix("\(dataFolder)/") && !path.split(separator: "/").contains("..")
    }
}
