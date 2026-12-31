import AVFoundation

enum VoiceResampler {
    /// Converts mono samples captured at `rate` into a recognizer clip.
    static func clip(from samples: [Float], rate: Double) throws -> VoiceClip {
        guard rate != VoiceClip.sampleRate else { return VoiceClip(samples: samples) }
        let output = try convert(samples, rate: rate, to: mono(rate: VoiceClip.sampleRate))
        guard let channel = output.floatChannelData?[0] else { throw VoiceInputError.microphoneUnavailable }
        return VoiceClip(samples: Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength))))
    }

    static func buffer(from clip: VoiceClip, format: AVAudioFormat) throws -> AVAudioPCMBuffer {
        try convert(clip.samples, rate: VoiceClip.sampleRate, to: format)
    }

    private static func mono(rate: Double) throws -> AVAudioFormat {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
            throw VoiceInputError.microphoneUnavailable
        }
        return format
    }

    private static func convert(
        _ samples: [Float],
        rate: Double,
        to format: AVAudioFormat
    ) throws -> AVAudioPCMBuffer {
        let source = try mono(rate: rate)
        let capacity = AVAudioFrameCount((Double(samples.count) * format.sampleRate / rate).rounded(.up)) +
            1024
        guard
            !samples.isEmpty,
            let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = input.floatChannelData?[0],
            let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity),
            let converter = AVAudioConverter(from: source, to: format)
        else { throw VoiceInputError.noSpeech }
        input.frameLength = input.frameCapacity
        channel.update(from: samples, count: samples.count)

        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = input
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            defer { pending = nil }
            status.pointee = pending == nil ? .endOfStream : .haveData
            return pending
        }
        if let failure {
            throw VoiceInputError.recognizerFailed(failure.localizedDescription)
        }
        return output
    }
}
