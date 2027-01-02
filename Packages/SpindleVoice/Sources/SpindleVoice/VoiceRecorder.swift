import AVFoundation
public import Foundation
import Synchronization

/// Captures one clip at a time from the microphone.
@MainActor
public protocol VoiceRecording: AnyObject {
    /// Calls `onInterruption` when a call or audio route change ends capture early.
    func start(onInterruption: @escaping @MainActor () -> Void) async throws
    /// What was recorded so far, while capture goes on.
    func snapshot() throws -> VoiceClip
    /// Ends capture and returns what was recorded.
    func stop() throws -> VoiceClip
}

/// Records one microphone clip in memory. Audio is never written to disk.
@MainActor
public final class VoiceRecorder: VoiceRecording {
    /// Longest clip kept, so a forgotten recording cannot grow without bound.
    public static let maximumDuration: TimeInterval = 180

    private var engine: AVAudioEngine?
    private var capture: SampleCapture?
    private var observers: [any NSObjectProtocol] = []

    public init() {}

    public func start(onInterruption: @escaping @MainActor () -> Void) async throws {
        guard await AVAudioApplication.requestRecordPermission()
        else { throw VoiceInputError.microphoneDenied }
        // The user may have left while the permission prompt was up.
        try Task.checkCancellation()
        try activateSession()
        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            deactivateSession()
            throw VoiceInputError.microphoneUnavailable
        }
        let capture = SampleCapture(rate: format.sampleRate, limit: Self.maximumDuration)
        capture.install(on: engine.inputNode, format: format)
        do {
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            deactivateSession()
            throw VoiceInputError.microphoneUnavailable
        }
        self.engine = engine
        self.capture = capture
        observeInterruptions(of: engine, handler: onInterruption)
    }

    public func snapshot() throws -> VoiceClip {
        guard let capture else { throw VoiceInputError.noSpeech }
        return try VoiceResampler.clip(from: capture.samples(), rate: capture.rate)
    }

    public func stop() throws -> VoiceClip {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        deactivateSession()
        guard let capture else { throw VoiceInputError.noSpeech }
        self.capture = nil
        return try VoiceResampler.clip(from: capture.samples(), rate: capture.rate)
    }

    private func observeInterruptions(of engine: AVAudioEngine, handler: @escaping @MainActor () -> Void) {
        var names: [(Notification.Name, Any?)] = [(.AVAudioEngineConfigurationChange, engine)]
        #if os(iOS)
            names.append((AVAudioSession.interruptionNotification, nil))
        #endif
        observers = names.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { _ in
                MainActor.assumeIsolated(handler)
            }
        }
    }

    private func activateSession() throws {
        #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            do {
                // Gym music keeps playing, quieter, and Bluetooth headphones keep their music profile.
                try session.setCategory(
                    .playAndRecord,
                    options: [.duckOthers, .allowBluetoothA2DP, .defaultToSpeaker]
                )
                try session.setActive(true)
            } catch {
                throw VoiceInputError.microphoneUnavailable
            }
        #endif
    }

    private func deactivateSession() {
        #if os(iOS)
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                // Another audio user already took over the session.
            }
        #endif
    }
}

/// Collects tap buffers from the audio thread.
final class SampleCapture: Sendable {
    let rate: Double
    private let limit: Int
    private let storage = Mutex<[Float]>([])

    init(rate: Double, limit: TimeInterval) {
        self.rate = rate
        self.limit = Int(rate * limit)
    }

    func samples() -> [Float] {
        storage.withLock { $0 }
    }

    /// Nonisolated so the tap closure does not inherit the main actor; it runs on the audio thread.
    nonisolated func install(on node: AVAudioNode, format: AVAudioFormat) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { [self] buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let chunk = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            storage.withLock { samples in
                samples += chunk.prefix(max(0, limit - samples.count))
            }
        }
    }
}
