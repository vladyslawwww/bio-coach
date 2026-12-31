import AVFoundation
import BioCoachVoice
import Foundation
import Testing

private let modelDirectory = ProcessInfo.processInfo.environment["BIOCOACH_VOICE_MODELS"]

/// Runs the real recognizers against local clips. Set `BIOCOACH_VOICE_MODELS` to a directory holding
/// unpacked TinyASR files plus `<language>.wav` (16 kHz mono) to enable it; CI has no 40 MB models.
@Suite("Voice recognizers on real audio", .enabled(if: modelDirectory != nil))
struct VoiceModelIntegrationTests {
    private func clip(_ name: String) throws -> VoiceClip {
        let directory = try URL(filePath: #require(modelDirectory))
        let file = try AVAudioFile(forReading: directory.appending(path: "\(name).wav"))
        let buffer = try #require(AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(file.length)
        ))
        try file.read(into: buffer)
        let channel = try #require(buffer.floatChannelData?[0])
        return VoiceClip(samples: Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))))
    }

    @Test("Detects and transcribes each spoken language", arguments: [
        ("en", "squat"), ("uk", "присідання"), ("pl", "przysiad"), ("ru", "приседания"),
    ])
    func tinyASR(name: String, expected: String) async throws {
        let store = try VoicePackStore(directory: URL(filePath: #require(modelDirectory)))
        let text = try await TinyASRTranscriber(packs: store)
            .transcribe(clip(name), languages: ["en", "ru", "uk", "pl"])
        #expect(text.lowercased().contains(expected), "\(text)")
    }

    @Test("Apple recognizes English")
    func apple() async throws {
        let text = try await AppleTranscriber().transcribe(clip("en"), language: "en-US")
        #expect(text.lowercased().contains("squat"), "\(text)")
    }
}
