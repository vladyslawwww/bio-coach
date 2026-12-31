import AVFoundation
import Testing

// WHITEBOX: feeds the microphone tap from an offline engine, so no live audio is recorded
@testable import BioCoachVoice

@Suite("Microphone capture")
struct SampleCaptureTests {
    /// Installs the tap from the main actor, as the recorder does, while audio renders elsewhere.
    @MainActor
    private func capture(seconds: Double, limit: Double) throws -> [Float] {
        let rate = 48000.0
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let frames = AVAudioFrameCount(rate * seconds)
        let tone = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        tone.frameLength = frames
        let channel = try #require(tone.floatChannelData?[0])
        for index in 0 ..< Int(frames) {
            channel[index] = 0.5
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let capture = SampleCapture(rate: rate, limit: limit)
        capture.install(on: player, format: format)
        try engine.start()
        player.scheduleBuffer(tone, completionHandler: nil)
        player.play()

        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096))
        while engine.manualRenderingSampleTime < AVAudioFramePosition(frames) {
            _ = try engine.renderOffline(4096, to: output)
        }
        player.removeTap(onBus: 0)
        engine.stop()
        return capture.samples()
    }

    @Test("Keeps the captured audio")
    @MainActor
    func keepsAudio() throws {
        let samples = try capture(seconds: 1, limit: 10)
        #expect(samples.count > 40000)
        #expect(samples.contains { abs($0 - 0.5) < 0.01 })
    }

    @Test("Stops growing at the limit")
    @MainActor
    func limit() throws {
        #expect(try capture(seconds: 1, limit: 0.25).count == 12000)
    }
}
