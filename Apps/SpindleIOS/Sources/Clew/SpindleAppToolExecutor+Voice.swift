import Foundation
import SpindleClew
import SpindleDomain
import SpindleVoice

extension SpindleAppToolExecutor {
    func isVoicePreferenceValid(_ key: String, text: String) -> Bool {
        switch key {
        case "voice_engine": VoiceEngine(rawValue: text) != nil
        case "voice_apple_language": text.isEmpty || voice.appleLanguages.contains(text)
        case "voice_languages": voice.canRecognize(VoiceInputStore.languageCodes(from: text))
        default: false
        }
    }

    private static let voicePackLanguages = Set(VoiceLanguagePack.all.flatMap(\.languages))
        .sorted().joined(separator: ", ")

    func writeVoicePack(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        await voice.refreshPacks()
        guard
            let language = call.arguments["language"]?.stringValue,
            let install = call.arguments["installed"]?.boolValue,
            let pack = VoiceLanguagePack.pack(covering: language, installed: voice.installedPacks)
        else { return errorOutcome(
            tool: call.name,
            message: "Provide an installed flag and one of these languages: \(Self.voicePackLanguages)"
        ) }

        let isInstalled = voice.installedPacks.contains(pack)
        if install, !isInstalled {
            guard await voice.downloadAndWait(pack) else {
                return errorOutcome(tool: call.name, message: voice.errorMessage ?? "The download failed.")
            }
        } else if !install, isInstalled {
            guard await voice.remove(pack) else {
                return errorOutcome(tool: call.name, message: voice.errorMessage ?? "The deletion failed.")
            }
        } else if !install {
            return errorOutcome(tool: call.name, message: "No installed voice pack covers \(language).")
        }
        if install {
            voice.setSpoken(language, true)
        }
        return settingChange(call, title: install ? "Voice pack ready" : "Voice pack removed", undo: nil)
    }
}
