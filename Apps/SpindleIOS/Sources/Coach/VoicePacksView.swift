import SpindleVoice
import SwiftUI

/// Downloads TinyASR packs and picks which of their languages to listen for.
struct VoicePacksView: View {
    let voice: VoiceInputStore
    @State private var search = ""

    var body: some View {
        SpindleList {
            if let error = voice.errorMessage {
                Text(error).font(.footnote).foregroundStyle(SpindlePalette.ink)
            }
            if !voice.installedPacks.isEmpty {
                Section {
                    ForEach(voice.installedLanguages, id: \.self) { code in
                        Toggle(VoiceLanguagePack.displayName(for: code), isOn: Binding(
                            get: { voice.spokenLanguages.contains(code) },
                            set: { voice.setSpoken(code, $0) }
                        ))
                    }
                } header: {
                    Text("Languages you speak")
                } footer: {
                    Text("Turn off languages you don't speak. Similar ones can be mistaken for each other.")
                }
                Section("Downloaded") {
                    ForEach(voice.installedPacks) { installedRow($0) }
                }
            }
            Section {
                ForEach(availablePacks) { availableRow($0) }
            } header: {
                Text("Available")
            } footer: {
                Text("TinyASR by telegram, apache license 2.0. Packs download from hugging face.")
            }
        }
        .searchable(text: $search, prompt: "Find a language")
        .navigationTitle("Voice languages")
        .navigationBarTitleDisplayMode(.inline)
        .task { await voice.refreshPacks() }
    }

    private var availablePacks: [VoiceLanguagePack] {
        VoiceLanguagePack.all
            .filter { pack in
                !voice.installedPacks.contains(pack)
                    && (search.isEmpty || title(pack).localizedCaseInsensitiveContains(search))
            }
            .sorted { title($0).localizedCompare(title($1)) == .orderedAscending }
    }

    private func installedRow(_ pack: VoiceLanguagePack) -> some View {
        HStack {
            packLabel(pack)
            Spacer()
            Button("Delete \(title(pack))", systemImage: "trash", role: .destructive) {
                Task { await voice.remove(pack) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
    }

    private func availableRow(_ pack: VoiceLanguagePack) -> some View {
        HStack {
            packLabel(pack)
            Spacer()
            if let progress = voice.downloads[pack.id] {
                ProgressView(value: progress).frame(width: 60)
                    .accessibilityLabel("Downloading \(title(pack))")
                Button("Cancel download", systemImage: "xmark.circle") { voice.cancelDownload(pack) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            } else {
                Button("Download \(title(pack))", systemImage: "arrow.down.circle") {
                    voice.startDownload(pack)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            }
        }
    }

    private func packLabel(_ pack: VoiceLanguagePack) -> some View {
        VStack(alignment: .leading) {
            Text(title(pack))
            Text(pack.downloadSize).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private func title(_ pack: VoiceLanguagePack) -> String {
        pack.languages.map { VoiceLanguagePack.displayName(for: $0) }.formatted(.list(type: .and))
    }
}

extension VoiceLanguagePack {
    var downloadSize: String {
        model.compressedBytes.formatted(.byteCount(style: .file))
    }
}
