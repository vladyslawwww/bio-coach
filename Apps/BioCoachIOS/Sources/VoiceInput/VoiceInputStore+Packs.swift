import BioCoachVoice
import Foundation

extension VoiceInputStore {
    // MARK: - Language packs

    var installedLanguages: [String] {
        installedPacks.flatMap(\.languages).reduce(into: []) {
            if !$0.contains($1) {
                $0.append($1)
            }
        }
    }

    func refreshPacks() async {
        installedPacks = await packs.installedPacks()
        let available = installedLanguages
        if !spokenLanguages.allSatisfy(available.contains) {
            spokenLanguages.removeAll { !available.contains($0) }
        }
    }

    /// Starts one download per pack; a repeated call joins the running one. True once installed.
    @discardableResult
    func startDownload(_ pack: VoiceLanguagePack) -> Task<Bool, Never> {
        if let running = downloadTasks[pack.id] {
            return running
        }
        let task = Task { await download(pack) }
        downloadTasks[pack.id] = task
        return task
    }

    func cancelDownload(_ pack: VoiceLanguagePack) {
        downloadTasks[pack.id]?.cancel()
    }

    private func download(_ pack: VoiceLanguagePack) async -> Bool {
        errorMessage = nil
        downloads[pack.id] = 0
        defer {
            downloads[pack.id] = nil
            downloadTasks[pack.id] = nil
        }
        do {
            try await packs.install(pack) { [weak self] value in
                Task { @MainActor in
                    guard let current = self?.downloads[pack.id], value > current else { return }
                    self?.downloads[pack.id] = value
                }
            }
        } catch {
            if !Task.isCancelled {
                errorMessage = error.localizedDescription
            }
            return false
        }
        await refreshPacks()
        spokenLanguages += pack.suggestedLanguages().filter { !spokenLanguages.contains($0) }
        return true
    }

    /// Returns true once the pack is gone.
    @discardableResult
    func remove(_ pack: VoiceLanguagePack) async -> Bool {
        errorMessage = nil
        guard phase == .idle else {
            errorMessage = "Finish dictating before deleting a language pack."
            return false
        }
        await perform { try await packs.remove(pack) }
        await refreshPacks()
        return !installedPacks.contains(pack)
    }

    func setSpoken(_ language: String, _ isSpoken: Bool) {
        spokenLanguages.removeAll { $0 == language }
        if isSpoken {
            spokenLanguages.append(language)
        }
    }

    // MARK: - Coach tools

    static func languageCodes(from text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    func canRecognize(_ languages: [String]) -> Bool {
        languages.allSatisfy(installedLanguages.contains)
    }

    func apply(engine newEngine: String?, appleLanguage newLanguage: String?, languages: String?) {
        if let choice = newEngine.flatMap(VoiceEngine.init(rawValue:)) {
            engine = choice
        }
        if let newLanguage {
            appleLanguage = newLanguage
        }
        if let languages {
            spokenLanguages = Self.languageCodes(from: languages).filter(installedLanguages.contains)
        }
    }
}
