import BioCoachVoice
import Foundation
import Synchronization
import Testing

// WHITEBOX: fake microphone and recognizer replace audio hardware
@testable import BioCoachVoiceInput

@MainActor
private final class FakeRecorder: VoiceRecording {
    private(set) var starts = 0
    private(set) var stops = 0
    private(set) var interrupt: @MainActor () -> Void = {}

    func start(onInterruption: @escaping @MainActor () -> Void) async throws {
        starts += 1
        interrupt = onInterruption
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
@Suite("Coach voice input")
struct VoiceInputStoreTests {
    private let recorder = FakeRecorder()
    private let downloader = FakeDownloader()

    private func store(
        prepare: @escaping @Sendable (VoiceRequest) async throws -> Void = { _ in }
    ) throws -> VoiceInputStore {
        let defaults = try #require(UserDefaults(suiteName: "voice-input-tests-\(UUID().uuidString)"))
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
            )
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

    @Test("Coach and the settings screen share one download per pack")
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
