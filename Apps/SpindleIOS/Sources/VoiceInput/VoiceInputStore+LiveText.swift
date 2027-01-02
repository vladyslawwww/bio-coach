import SpindleVoice

extension VoiceInputStore {
    /// Reads the recording again and again until it ends. Waits longer as it grows, to keep the phone cool.
    func showLiveText(_ request: VoiceRequest) async {
        let clock = ContinuousClock()
        var pause = liveInterval
        do {
            while true {
                try await Task.sleep(for: pause)
                let started = clock.now
                await updateLiveText(request)
                pause = max(liveInterval, (clock.now - started) * 3)
            }
        } catch {
            // The recording ended.
        }
    }

    private func updateLiveText(_ request: VoiceRequest) async {
        do {
            let text = try await recognition.transcribe(recorder.snapshot(), request)
            try Task.checkCancellation()
            liveText = text
        } catch {
            // Nothing was said yet, or the recording ended. The final reading reports what is wrong.
        }
    }
}
