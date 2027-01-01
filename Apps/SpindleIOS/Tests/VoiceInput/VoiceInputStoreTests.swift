import Foundation
import SpindleVoice
import Synchronization
import Testing

// WHITEBOX: fake microphone and recognizer replace audio hardware
@testable import SpindleVoiceInput

@MainActor
private final class FakeRecorder: VoiceRecording {
    private(set) var starts = 0
    private(set) var stops = 0
    private(set) var interrupt: @MainActor () -> Void = {}
    /// Early readings that find no speech yet.
    var silentSnapshots = 0

    func start(onInterruption: @escaping @MainActor () -> Void) async throws {
        starts += 1
        interrupt = onInterruption
    }

    func snapshot() throws -> VoiceClip {
        if silentSnapshots > 0 {
            silentSnapshots -= 1
            throw VoiceInputError.noSpeech
        }
        return VoiceClip(samples: [0.25])
    }

    func stop() throws -> VoiceClip {
        stops += 1
        return VoiceClip(samples: [0.5])
    }
}

/// Holds callers until opened.
private final class Gate: Sendable {
    private let stream = AsyncStream<Void>.makeStream()

    func open() {
        stream.continuation.finish()
    }

    func wait() async {
        for await _ in stream.stream {}
    }
}

private final class FakeDownloader: VoicePackDownloading {
    let requests = Mutex(0)
    let gate = Gate()

    func download(_: URL, progress _: @escaping @Sendable (Double) -> Void) async throws -> URL {
        requests.withLock { $0 += 1 }
        await gate.wait()
        throw VoiceInputError.downloadFailed(500)
    }
}

@MainActor
@Suite("Clew voice input")
final class VoiceInputStoreTests {
    private let suite = "voice-input-tests-\(UUID().uuidString)"
    private let recorder = FakeRecorder()
    private let downloader = FakeDownloader()

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func store(
        prepare: @escaping @Sendable (VoiceRequest) async throws -> Void = { _ in }
    ) throws -> VoiceInputStore {
        let defaults = try #require(UserDefaults(suiteName: suite))
        return VoiceInputStore(
            preferences: VoicePreferences(defaults: defaults),
            packs: VoicePackStore(
                directory: URL.temporaryDirectory.appending(path: "voice-input-\(UUID().uuidString)"),
                downloader: downloader
            ),
            recorder: recorder,
            recognition: VoiceRecognition(
                prepare: prepare,
                transcribe: { _, request in "\(request.engine.rawValue) \(request.vocabulary.joined())" }
            ),
            liveInterval: .zero
        )
    }

    private func isRecording(_ store: VoiceInputStore) -> Bool {
        if case .recording = store.phase {
            true
        } else {
            false
        }
    }

    @Test("Changing the engine mid-recording does not affect what was said")
    func capturesSettingsAtStart() async throws {
        let store = try store()
        var heard: [String] = []
        store.toggle(vocabulary: ["RIR"]) { heard.append($0) }
        await store.work?.value
        #expect(isRecording(store))
        store.engine = .tinyASR
        store.toggle(vocabulary: ["other"]) { _ in heard.append("wrong") }
        #expect(store.phase == .transcribing)
        await store.work?.value
        #expect(heard == ["apple RIR"])
        #expect(store.phase == .idle)
    }

    @Test("Text appears after a pause and is gone once it was delivered")
    func liveText() async throws {
        recorder.silentSnapshots = 2
        let store = try store()
        store.toggle(vocabulary: ["squat"]) { _ in }
        await store.work?.value
        while store.liveText.isEmpty {
            await Task.yield()
        }
        #expect(store.liveText == "apple squat")
        #expect(isRecording(store))
        store.finish()
        await store.work?.value
        #expect(store.liveText.isEmpty)
    }

    @Test("Leaving while the microphone starts never opens it")
    func cancelsStart() async throws {
        let gate = Gate()
        let store = try store { _ in await gate.wait() }
        store.toggle(vocabulary: []) { _ in }
        #expect(store.phase == .starting)
        store.finish()
        #expect(store.phase == .idle)
        gate.open()
        await store.work?.value
        #expect(recorder.starts == 0)
        #expect(store.errorMessage == nil)
    }

    @Test("A cancelled start does not disturb the one that replaced it")
    func restart() async throws {
        // Told apart by vocabulary, because the two starts can reach `prepare` in either order.
        let gates = ["first": Gate(), "second": Gate()]
        let store = try store { request in
            await gates[request.vocabulary.joined()]?.wait()
        }
        store.toggle(vocabulary: ["first"]) { _ in }
        let cancelled = store.work
        store.finish()
        store.toggle(vocabulary: ["second"]) { _ in }
        await cancelled?.value
        #expect(store.phase == .starting)
        gates["second"]?.open()
        await store.work?.value
        #expect(isRecording(store))
        #expect(recorder.starts == 1)
    }

    @Test("Downloading again right after a cancel starts over")
    func restartDownload() async throws {
        let store = try store()
        let pack = try #require(VoiceLanguagePack.pack(covering: "pl"))
        let cancelled = store.startDownload(pack)
        store.cancelDownload(pack)
        let replacement = store.startDownload(pack)
        #expect(replacement != cancelled)
        #expect(await !cancelled.value)
        #expect(store.startDownload(pack) == replacement)
        downloader.gate.open()
        #expect(await !replacement.value)
        #expect(downloader.requests.withLock { $0 } == 2)
        #expect(store.downloadTasks.isEmpty)
    }

    @Test("Pausing Clew cancels only a download it started")
    func pausedCaller() async throws {
        let store = try store()
        let pack = try #require(VoiceLanguagePack.pack(covering: "pl"))
        let caller = Task { await store.downloadAndWait(pack) }
        caller.cancel()
        #expect(await !caller.value)
        #expect(store.errorMessage == nil)

        let download = store.startDownload(pack)
        let joined = Task { await store.downloadAndWait(pack) }
        joined.cancel()
        await Task.yield()
        #expect(!download.isCancelled)
        downloader.gate.open()
        #expect(await !joined.value)
        #expect(!download.isCancelled)
    }

    @Test("A recognizer that is not ready fails before recording")
    func failsBeforeRecording() async throws {
        let store = try store { _ in throw VoiceInputError.unsupportedLanguage("xx") }
        store.toggle(vocabulary: []) { _ in }
        await store.work?.value
        #expect(recorder.starts == 0)
        #expect(store.phase == .idle)
        #expect(store.errorMessage == VoiceInputError.unsupportedLanguage("xx").localizedDescription)
        store.engine = .tinyASR
        #expect(store.errorMessage == nil)
    }

    @Test("An interruption transcribes what was captured")
    func interruption() async throws {
        let store = try store()
        var heard: [String] = []
        store.toggle(vocabulary: []) { heard.append($0) }
        await store.work?.value
        recorder.interrupt()
        await store.work?.value
        #expect(heard == ["apple "])
        #expect(recorder.stops == 1)
    }

    @Test("A pack cannot be deleted while recording")
    func removeWhileRecording() async throws {
        let store = try store()
        let pack = try #require(VoiceLanguagePack.pack(covering: "pl"))
        store.toggle(vocabulary: []) { _ in }
        await store.work?.value
        #expect(await !store.remove(pack))
        #expect(store.errorMessage != nil)
    }

    @Test("Clew and the settings screen share one download per pack")
    func sharedDownload() async throws {
        let store = try store()
        let pack = try #require(VoiceLanguagePack.pack(covering: "pl"))
        let first = store.startDownload(pack)
        #expect(store.startDownload(pack) == first)
        downloader.gate.open()
        #expect(await !first.value)
        #expect(downloader.requests.withLock { $0 } == 1)
        #expect(store.downloads.isEmpty)
        #expect(store.errorMessage == VoiceInputError.downloadFailed(500).localizedDescription)
    }
}
