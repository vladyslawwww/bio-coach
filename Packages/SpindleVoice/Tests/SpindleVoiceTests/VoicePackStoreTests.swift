import Foundation
import Synchronization
import Testing

// WHITEBOX: a small fixture catalog replaces the real 35 MB downloads
@testable import SpindleVoice

/// "hello voice\n" compressed with `gzip -n`.
private let helloGzip = Data(base64Encoded: "H4sIAAAAAAAAA8tIzcnJVyjLz0xO5QIAak4L8QwAAAA=") ?? Data()

private final class FixtureDownloader: VoicePackDownloading {
    private let payload: Data
    private let failing: String?
    private let beforeDownload: @Sendable (String) async throws -> Void
    private let requested = Mutex<[String]>([])

    init(
        payload: Data = helloGzip,
        failing: String? = nil,
        beforeDownload: @escaping @Sendable (String) async throws -> Void = { _ in }
    ) {
        self.payload = payload
        self.failing = failing
        self.beforeDownload = beforeDownload
    }

    var requestedFiles: [String] {
        requested.withLock { $0 }
    }

    func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        requested.withLock { $0.append(url.lastPathComponent) }
        try await beforeDownload(url.lastPathComponent)
        if url.lastPathComponent == failing {
            throw VoiceInputError.downloadFailed(500)
        }
        progress(0.5)
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try payload.write(to: file)
        return file
    }
}

@Suite("Voice language packs")
struct VoicePackStoreTests {
    private let directory = URL.temporaryDirectory.appending(path: "voice-tests-\(UUID().uuidString)")
    private let polish = Self.pack("pl", languages: ["pl"])
    private let english = Self.pack("en-uk", languages: ["en", "uk"])

    private static func file(_ name: String) -> VoiceModelFile {
        VoiceModelFile(name: name, compressedBytes: 100, sha256: VoicePackStore.sha256(helloGzip))
    }

    private static func pack(_ id: String, languages: [String]) -> VoiceLanguagePack {
        VoiceLanguagePack(id: id, languages: languages, model: file("\(id).tzf"))
    }

    private func store(_ downloader: FixtureDownloader) -> VoicePackStore {
        VoicePackStore(
            directory: directory,
            downloader: downloader,
            catalog: [english, polish],
            sharedFiles: [Self.file("vad"), Self.file("lid")]
        )
    }

    @Test("Installs a verified pack and unpacks it")
    func install() async throws {
        let downloader = FixtureDownloader()
        let store = store(downloader)
        let reported = Mutex<[Double]>([])
        try await store.install(polish) { value in reported.withLock { $0.append(value) } }

        #expect(await store.installedPacks() == [polish])
        #expect(downloader.requestedFiles == ["vad.gz", "lid.gz", "pl.tzf.gz"])
        let expected: [Double] = [50.0 / 300, 150.0 / 300, 250.0 / 300, 1]
        #expect(reported.withLock { $0 } == expected)
        let contents = try String(contentsOf: directory.appending(path: "pl.tzf"), encoding: .utf8)
        #expect(contents == "hello voice\n")
        #expect(await store.model(for: "pl")?.model.lastPathComponent == "pl.tzf")
        #expect(await store.model(for: "uk") == nil)
    }

    @Test("Later packs reuse the shared files")
    func sharedFilesDownloadOnce() async throws {
        let downloader = FixtureDownloader()
        let store = store(downloader)
        try await store.install(polish)
        try await store.install(english)
        #expect(downloader.requestedFiles == ["vad.gz", "lid.gz", "pl.tzf.gz", "en-uk.tzf.gz"])
    }

    @Test("Rejects a download whose checksum does not match")
    func checksumMismatch() async throws {
        let store = store(FixtureDownloader(payload: helloGzip + [0]))
        await #expect(throws: VoiceInputError.corruptedDownload) { try await store.install(polish) }
        #expect(await store.installedPacks().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("Removing the last pack also removes the shared files")
    func remove() async throws {
        let store = store(FixtureDownloader())
        try await store.install(polish)
        try await store.install(english)
        try await store.remove(polish)
        #expect(await store.installedPacks() == [english])
        try await store.remove(english)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test("Deleting a pack while another downloads keeps the shared files")
    func removeDuringInstall() async throws {
        let polish = polish
        let holder = Mutex<VoicePackStore?>(nil)
        let store = store(FixtureDownloader { name in
            if name == "en-uk.tzf.gz" {
                try await holder.withLock { $0 }?.remove(polish)
            }
        })
        holder.withLock { $0 = store }
        try await store.install(polish)
        try await store.install(english)
        #expect(await store.installedPacks() == [english])
    }

    @Test("A failed first download leaves nothing behind")
    func failedInstallCleansUp() async throws {
        let store = store(FixtureDownloader(failing: "pl.tzf.gz"))
        await #expect(throws: VoiceInputError.downloadFailed(500)) { try await store.install(polish) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test("Transcribing without a pack asks for a download")
    func missingPack() async {
        let transcriber = TinyASRTranscriber(packs: store(FixtureDownloader()))
        await #expect(throws: VoiceInputError.noLanguagePack) {
            try await transcriber.transcribe(VoiceClip(samples: [0]), languages: ["pl"])
        }
    }
}

@Suite("Voice catalog, transcript, and preferences")
struct VoiceModelTests {
    @Test("Every catalog row is complete and downloads over HTTPS from the pinned revision")
    func catalog() throws {
        let packs = VoiceLanguagePack.all
        #expect(packs.count == VoiceLanguagePack.catalog.split(separator: "\n").count)
        #expect(Set(packs.map(\.id)).count == packs.count)
        for pack in packs {
            #expect(!pack.languages.isEmpty)
            #expect(Data(base64Encoded: pack.model.sha256)?.count == 32)
            let url = try #require(pack.model.remoteURL)
            #expect(url.scheme == "https")
            #expect(url.path.contains(VoiceModelFile.revision))
        }
    }

    @Test("Malformed catalog rows are ignored", arguments: ["", "pl|pl|12", "pl|pl|many|abc"])
    func malformedRow(row: String) {
        #expect(VoiceLanguagePack.parse(row[...]) == nil)
    }

    @Test("Suggests only languages the device already uses, else the whole pack")
    func suggestions() throws {
        let pack = try #require(VoiceLanguagePack.pack(covering: "uk"))
        #expect(pack.languages == ["en", "ru", "uk"])
        #expect(pack.suggestedLanguages(preferred: ["en-GB", "uk-UA"]) == ["en", "uk"])
        #expect(pack.suggestedLanguages(preferred: ["ja-JP"]) == ["en", "ru", "uk"])
    }

    @Test("Prefers an installed pack that already covers the language")
    func installedPackWins() throws {
        let installed = try #require(VoiceLanguagePack.pack(covering: "uk"))
        #expect(VoiceLanguagePack.pack(covering: "en", installed: [installed]) == installed)
        #expect(VoiceLanguagePack.pack(covering: "en") != installed)
        #expect(VoiceLanguagePack.pack(covering: "xx") == nil)
    }

    @Test("Commits append, a replace rewrites, and partials are ignored")
    func transcript() throws {
        var transcript = TinyASRTranscript()
        try transcript.apply(nil)
        try transcript
            .apply(#"[{"type":"commit","words":[{"text":"Bench"},{"text":"80"}]},{"type":"partial"}]"#)
        try transcript.apply(#"[{"type":"commit","words":[{"text":"%","join":true}]}]"#)
        #expect(transcript.text == "Bench 80%")
        try transcript.apply(#"[{"type":"replace","words":[{"text":"Squat"}]}]"#)
        #expect(transcript.text == "Squat")
        #expect(throws: VoiceInputError.self) { try transcript.apply("nope") }
    }

    @Test("Gzip headers with a file name decode; other data is rejected")
    func gzip() throws {
        var named = helloGzip
        named[3] = 0x08
        named.insert(contentsOf: Array("pack\0".utf8), at: 10)
        #expect(try GzipDecoder.decode(named) == Data("hello voice\n".utf8))
        #expect(throws: VoiceInputError.corruptedDownload) { try GzipDecoder.decode(Data(count: 64)) }
        #expect(throws: VoiceInputError.corruptedDownload) { try GzipDecoder.decode(helloGzip.prefix(12)) }
    }

    @Test("Clips gain silence on both sides so edge words survive")
    func padding() {
        let padded = TinyASRWorker.padded([1])
        #expect(padded.count == 19201)
        #expect(padded[9600] == 1)
        #expect(padded.filter { $0 != 0 }.count == 1)
    }

    @Test("Resampling keeps the clip duration")
    func resampling() throws {
        let clip = try VoiceResampler.clip(from: [Float](repeating: 0.1, count: 48000), rate: 48000)
        #expect(abs(Double(clip.samples.count) / 16000 - 1) < 0.02)
        #expect(throws: VoiceInputError.noSpeech) { try VoiceResampler.clip(from: [], rate: 48000) }
    }

    @Test("Apple is the default engine and choices persist")
    func preferences() throws {
        let suite = "voice-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = VoicePreferences(defaults: defaults)
        #expect(preferences.engine == .apple)
        #expect(preferences.appleLanguage.isEmpty)
        #expect(preferences.spokenLanguages.isEmpty)

        preferences.engine = .tinyASR
        preferences.spokenLanguages = ["en", "uk"]
        let reloaded = VoicePreferences(defaults: defaults)
        #expect(reloaded.engine == .tinyASR)
        #expect(reloaded.spokenLanguages == ["en", "uk"])
    }
}
