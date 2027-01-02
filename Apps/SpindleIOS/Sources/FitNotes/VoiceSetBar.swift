import SpindleDomain
import SwiftUI

/// Shown above the bottom edge while a set is being said, and after it until dismissed.
struct VoiceSetBar: View {
    let voice: VoiceInputStore
    /// What to say, while nothing was heard yet.
    let prompt: String
    @Binding var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            VoiceErrorBanner(voice: voice)
            if voice.phase != .idle {
                HStack {
                    Text(voice.liveText.isEmpty ? prompt : voice.liveText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VoiceButton(voice: voice, purpose: prompt) { voice.finish() }
                }
            } else if let notice {
                HStack {
                    Text(notice).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Dismiss", systemImage: "xmark") { self.notice = nil }
                        .labelStyle(.iconOnly)
                        .buttonStyle(SpindleTextButtonStyle())
                }
            }
        }
        .foregroundStyle(SpindlePalette.ink)
        .padding(.horizontal, SpindleSpacing.lg)
        .padding(.vertical, isEmpty ? 0 : SpindleSpacing.sm)
        .background(SpindlePalette.canvasPrimary)
    }

    private var isEmpty: Bool {
        voice.phase == .idle && notice == nil && voice.errorMessage == nil
    }
}

extension SpokenSet {
    /// "80 kg × 8, 2 in reserve", with only what was said. Nil when no number was.
    var heard: String? {
        let load = loadKg.map { $0 == 0 ? "bodyweight" : "\($0.formatted()) kg" }
        let work = [load, reps.map { "\($0) reps" }].compactMap(\.self).joined(separator: " × ")
        let parts = [isWarmup ? "warm-up" : nil, work.isEmpty ? nil : work, rir.map { "\($0) in reserve" }]
            .compactMap(\.self)
        return loadKg == nil && reps == nil && rir == nil ? nil : parts.joined(separator: ", ")
    }
}
