import CryptoKit
public import Foundation

/// Files TinyASR needs to recognize one language.
struct InstalledVoiceModel: Equatable, Sendable {
    let model: URL
    let voiceActivity: URL
    let languageDetector: URL
}

/// Downloads, verifies, and removes TinyASR language packs in one app-owned directory.
public actor VoicePackStore {
    private let directory: URL
    private let downloader: any VoicePackDownloading
    private let catalog: [VoiceLanguagePack]
    private let sharedFiles: [VoiceModelFile]
    private var activeInstalls = 0

    public init(
        directory: URL = URL.applicationSupportDirectory
            .appending(path: "VoicePacks/\(VoiceModelFile.revision)"),
        downloader: any VoicePackDownloading = URLSessionVoicePackDownloader()
    ) {
        self.init(
            directory: directory,
            downloader: downloader,
            catalog: VoiceLanguagePack.all,
            sharedFiles: VoiceModelFile.shared
        )
    }

    init(
        directory: URL,
        downloader: any VoicePackDownloading,
        catalog: [VoiceLanguagePack],
        sharedFiles: [VoiceModelFile]
    ) {
        self.directory = directory
        self.downloader = downloader
        self.catalog = catalog
        self.sharedFiles = sharedFiles
    }

    public func installedPacks() -> [VoiceLanguagePack] {
        guard sharedFiles.allSatisfy(isInstalled) else { return [] }
        return catalog.filter { isInstalled($0.model) }
    }

    public func install(
        _ pack: VoiceLanguagePack,
        progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws {
        activeInstalls += 1
        defer {
            activeInstalls -= 1
            discardUnusedSharedFiles()
        }
        // The model goes last: a pack only counts as installed once everything it needs is there.
        let missing = (sharedFiles + [pack.model]).filter { !isInstalled($0) }
        let total = Double(missing.reduce(0) { $0 + $1.compressedBytes })
        var finished = 0.0
        for file in missing {
            let base = finished
            let share = Double(file.compressedBytes)
            try await fetch(file) { progress((base + $0 * share) / total) }
            finished += share
        }
        progress(1)
    }

    /// Removes a pack, and the shared files once no pack is left.
    public func remove(_ pack: VoiceLanguagePack) throws {
        try delete(pack.model)
        discardUnusedSharedFiles()
    }

    /// A running install relies on the shared files it found, so they stay until it ends.
    private func discardUnusedSharedFiles() {
        guard activeInstalls == 0, !catalog.contains(where: { isInstalled($0.model) }) else { return }
        for file in sharedFiles where isInstalled(file) {
            discard(location(of: file))
        }
    }

    func model(for language: String) -> InstalledVoiceModel? {
        guard let pack = installedPacks().first(where: { $0.languages.contains(language) })
        else { return nil }
        return InstalledVoiceModel(
            model: location(of: pack.model),
            voiceActivity: location(of: .voiceActivity),
            languageDetector: location(of: .languageDetector)
        )
    }

    private func fetch(
        _ file: VoiceModelFile,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let url = file.remoteURL else { throw VoiceInputError.corruptedDownload }
        let download = try await downloader.download(url, progress: progress)
        defer { discard(download) }
        try Task.checkCancellation()
        let compressed = try Data(contentsOf: download, options: .mappedIfSafe)
        guard Self.sha256(compressed) == file.sha256 else { throw VoiceInputError.corruptedDownload }
        try prepareDirectory()
        try GzipDecoder.decode(compressed).write(to: location(of: file), options: .atomic)
    }

    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = directory
        try target.setResourceValues(values)
    }

    private func discard(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            // Leftovers are harmless: temporary files get purged and shared files get reused.
        }
    }

    private func delete(_ file: VoiceModelFile) throws {
        guard isInstalled(file) else { return }
        try FileManager.default.removeItem(at: location(of: file))
    }

    private func isInstalled(_ file: VoiceModelFile) -> Bool {
        FileManager.default.fileExists(atPath: location(of: file).path)
    }

    private func location(of file: VoiceModelFile) -> URL {
        directory.appending(path: file.name)
    }

    static func sha256(_ data: Data) -> String {
        Data(SHA256.hash(data: data)).base64EncodedString()
    }
}
