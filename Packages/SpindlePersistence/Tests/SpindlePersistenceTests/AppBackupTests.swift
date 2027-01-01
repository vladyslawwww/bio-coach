import Foundation
import SpindleDomain
import SpindlePersistence
import SQLite3
import Testing

@Suite("Whole-app backup")
struct AppBackupTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "backup-\(UUID().uuidString)")
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private struct Phone {
        let store: AppBackupStore
        let folder: URL
        let domain: String

        var settings: [String: Any] {
            UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        }
    }

    private func phone(_ name: String, settings: [String: Any] = [:]) -> Phone {
        let folder = root.appending(path: name)
        let domain = "backup-test-\(name)-\(UUID().uuidString)"
        UserDefaults.standard.setPersistentDomain(settings, forName: domain)
        return Phone(
            store: AppBackupStore(root: folder, settingsDomain: domain),
            folder: folder,
            domain: domain
        )
    }

    private func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: file)
    }

    @Test("AC-2: a backup replaces the other phone's files, database and settings at its next launch")
    func restoresEverything() throws {
        let source = phone("old", settings: [
            "spindle.design.appearance": "indigo",
            "AppleLanguages": ["pl"],
        ])
        try write("[1]", to: source.folder.appending(path: "Spindle/workouts.json"))
        try write("photo", to: source.folder.appending(path: "Spindle/photos/front.jpg"))
        try write("model", to: source.folder.appending(path: "VoicePacks/en.bin"))
        let open = try openDatabase(in: source.folder)
        defer { sqlite3_close(open) }

        let target = phone("new", settings: [
            "spindle.design.appearance": "dark",
            "voice.engine": "tinyASR",
            "AppleLanguages": ["en"],
        ])
        try write("[2]", to: target.folder.appending(path: "Spindle/workouts.json"))
        try write("[3]", to: target.folder.appending(path: "Spindle/conditioning.json"))
        try write("old journal", to: target.folder.appending(path: "default.store-wal"))
        try target.store.prepareRestore(source.store.export(at: date))
        #expect(try String(
            contentsOf: target.folder.appending(path: "Spindle/workouts.json"), encoding: .utf8
        ) == "[2]")

        #expect(try target.store.applyPendingRestore())

        #expect(try String(
            contentsOf: target.folder.appending(path: "Spindle/workouts.json"), encoding: .utf8
        ) == "[1]")
        #expect(try String(
            contentsOf: target.folder.appending(path: "Spindle/photos/front.jpg"), encoding: .utf8
        ) == "photo")
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.folder.path).sorted()
            == ["Spindle", "default.store"])
        #expect(!FileManager.default.fileExists(
            atPath: target.folder.appending(path: "Spindle/conditioning.json").path
        ))
        #expect(try checkInCount(in: target.folder) == 1)
        #expect(target.settings["spindle.design.appearance"] as? String == "indigo")
        #expect(target.settings["voice.engine"] == nil)
        #expect(target.settings["AppleLanguages"] as? [String] == ["en"])
        #expect(try !target.store.applyPendingRestore())
        try FileManager.default.removeItem(at: root)
    }

    @Test("A backup knows when it was made and works before anything was logged")
    func emptyApp() throws {
        let source = phone("empty").store
        #expect(try source.read(source.export(at: date)).createdAt == date)
        #expect(try !source.applyPendingRestore())
    }

    @Test("A waiting restore is visible, and cancelling it keeps the current data")
    func cancelsRestore() throws {
        let target = phone("cancel")
        let log = target.folder.appending(path: "Spindle/workouts.json")
        let backup = try target.store.export(at: date)
        try write("[2]", to: log)
        #expect(!target.store.hasPendingRestore)
        try target.store.prepareRestore(backup)
        #expect(target.store.hasPendingRestore)

        try target.store.cancelRestore()

        #expect(!target.store.hasPendingRestore)
        #expect(try !target.store.applyPendingRestore())
        #expect(try Data(contentsOf: log) == Data("[2]".utf8))
        try FileManager.default.removeItem(at: root)
    }

    @Test("Files kept out of iCloud stay out of it after a restore")
    func keepsFilesOnDevice() throws {
        let target = phone("private")
        var photo = target.folder.appending(path: "Spindle/front.jpg")
        let log = target.folder.appending(path: "Spindle/workouts.json")
        try write("photo", to: photo)
        try write("[1]", to: log)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try photo.setResourceValues(values)

        try target.store.prepareRestore(target.store.export(at: date))
        #expect(try target.store.applyPendingRestore())

        let excluded = try [photo, log].map { file in
            // A new URL, because the old one remembers its values.
            try URL(filePath: file.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
                .isExcludedFromBackup
        }
        #expect(excluded == [true, false])
        try FileManager.default.removeItem(at: root)
    }

    @Test("A file that is not a backup is refused and changes nothing", arguments: [
        "hello", "<plist version=\"1.0\"><dict/></plist>",
    ])
    func refusesOtherFiles(text: String) throws {
        let target = phone("refuse-\(text.count)")
        #expect(throws: AppBackupError.notABackup) { try target.store.prepareRestore(Data(text.utf8)) }
        #expect(!FileManager.default.fileExists(atPath: target.folder.path))
    }

    @Test("A backup cannot write outside Spindle's own files", arguments: [
        "Spindle/../../escape.txt", "other.txt", "/etc/hosts",
    ])
    func refusesOutsidePaths(path: String) throws {
        let settings = try PropertyListSerialization.data(fromPropertyList: [:], format: .binary, options: 0)
        let backup: [String: Any] = [
            "createdAt": date,
            "files": [path: ["data": Data(), "locksWithDevice": false, "staysOnDevice": false]],
            "settings": settings,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: backup, format: .binary, options: 0)
        #expect(throws: AppBackupError.notABackup) { try phone("escape").store.read(data) }
    }

    /// Leaves the row in the write-ahead log, as the running app does.
    private func openDatabase(in folder: URL) throws -> OpaquePointer? {
        var database: OpaquePointer?
        try #require(sqlite3_open(folder.appending(path: "default.store").path, &database) == SQLITE_OK)
        try #require(sqlite3_exec(
            database,
            "PRAGMA journal_mode=WAL; CREATE TABLE day(id TEXT); INSERT INTO day VALUES('2027-01-01');",
            nil,
            nil,
            nil
        ) == SQLITE_OK)
        return database
    }

    private func checkInCount(in folder: URL) throws -> Int32 {
        var database: OpaquePointer?
        var statement: OpaquePointer?
        defer {
            sqlite3_finalize(statement)
            sqlite3_close(database)
        }
        let file = folder.appending(path: "default.store").path
        try #require(sqlite3_open(file, &database) == SQLITE_OK)
        try #require(sqlite3_prepare_v2(
            database, "SELECT count(*) FROM day", -1, &statement, nil
        ) == SQLITE_OK)
        try #require(sqlite3_step(statement) == SQLITE_ROW)
        return sqlite3_column_int(statement, 0)
    }
}
