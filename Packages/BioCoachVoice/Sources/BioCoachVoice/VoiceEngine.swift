public import Foundation

/// Speech recognizer used by the Coach microphone. Apple is the default.
public enum VoiceEngine: String, CaseIterable, Sendable {
    case apple
    case tinyASR
}

public enum VoiceInputError: LocalizedError, Equatable {
    case microphoneDenied
    case microphoneUnavailable
    case appleRequiresNewerOS
    case unsupportedLanguage(String)
    case noLanguagePack
    case downloadFailed(Int)
    case corruptedDownload
    case recognizerFailed(String)
    case noSpeech

    public var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            "Allow microphone access for BioCoach in iOS Settings."
        case .microphoneUnavailable:
            "The microphone is unavailable. Try again in a moment."
        case .appleRequiresNewerOS:
            "Apple voice input needs iOS 26. Switch to TinyASR in AI Settings, or use the keyboard mic."
        case let .unsupportedLanguage(code):
            "Apple voice input does not support \(code) on this device. Choose another language or TinyASR."
        case .noLanguagePack:
            "Download a TinyASR language pack in AI Settings first."
        case let .downloadFailed(status):
            "The language pack download failed (HTTP \(status)). Try again."
        case .corruptedDownload:
            "The language pack failed its integrity check and was discarded. Try again."
        case let .recognizerFailed(reason):
            "Voice recognition failed: \(reason)"
        case .noSpeech:
            "No speech was recognized."
        }
    }
}

/// Mono Float32 samples in [-1, 1] at the rate every recognizer here expects.
public struct VoiceClip: Sendable, Equatable {
    public static let sampleRate = 16000.0

    public let samples: [Float]

    public init(samples: [Float]) {
        self.samples = samples
    }

    public var duration: TimeInterval {
        Double(samples.count) / Self.sampleRate
    }
}
