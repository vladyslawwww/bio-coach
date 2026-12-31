import BioCoachCoach
import BioCoachDomain
import BioCoachVoice
import Foundation

extension BioCoachAppToolExecutor {
    /// Gym words that bias recognition: shorthand plus the most recently trained exercises.
    func voiceVocabulary() -> [String] {
        let recent = trainingStore.state.history
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(20)
            .flatMap(\.sets)
            .map(\.exerciseName)
        return (["RIR", "RPE", "MVS"] + recent)
            .reduce(into: []) {
                if !$0.contains($1) {
                    $0.append($1)
                }
            }
            .prefix(30)
            .map(\.self)
    }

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

        let names = pack.languages.map { VoiceLanguagePack.displayName(for: $0) }.formatted()
        let isInstalled = voice.installedPacks.contains(pack)
        if install, !isInstalled {
            guard await approve("Download the \(pack.downloadSize) voice pack for \(names)?") else {
                return errorOutcome(tool: call.name, message: "The download was declined. Do not retry.")
            }
            guard await voice.startDownload(pack).value else {
                return errorOutcome(tool: call.name, message: voice.errorMessage ?? "The download failed.")
            }
        } else if !install, isInstalled {
            guard await approve("Delete the voice pack for \(names)?") else {
                return errorOutcome(tool: call.name, message: "The deletion was declined. Do not retry.")
            }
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
