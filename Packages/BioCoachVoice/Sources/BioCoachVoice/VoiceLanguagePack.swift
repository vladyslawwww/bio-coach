public import Foundation

/// One gzip file in the pinned TinyASR model release.
public struct VoiceModelFile: Sendable, Equatable {
    /// Pinned so a changed upstream file can never replace the audited one.
    public static let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"

    static let repository = "https://huggingface.co/TelegramMessenger/TinyASR"

    public let name: String
    public let compressedBytes: Int
    /// Base64 digest of the compressed file.
    public let sha256: String

    static let voiceActivity = Self(
        name: "silero_vad.onnx",
        compressedBytes: 1_936_861,
        sha256: "T0/QlPfQWoUtA3xcGQyR/SwLhwR/T3iNpjrXMi5/vBM="
    )
    static let languageDetector = Self(
        name: "tinylid.bin",
        compressedBytes: 3_877_996,
        sha256: "QCN5Y9YBKzGsimKj7+iH8KGhoH7W3Zm/Cz5ItzkCmHY="
    )

    /// Files every pack needs, downloaded once with the first pack.
    static let shared = [voiceActivity, languageDetector]

    var remoteURL: URL? {
        URL(
            string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/\(Self.revision)/models/\(name).gz"
        )
    }
}

/// A downloadable TinyASR model covering one or more languages.
public struct VoiceLanguagePack: Sendable, Equatable, Identifiable {
    public let id: String
    /// Codes accepted by the TinyASR model, in model order.
    public let languages: [String]
    public let model: VoiceModelFile

    public static func displayName(for language: String, locale: Locale = .current) -> String {
        switch language {
        case "ku-Kurmanji": "Kurdish (Kurmanji)"
        case "ku-Sorani": "Kurdish (Sorani)"
        default: locale.localizedString(forIdentifier: language) ?? language
        }
    }

    /// Languages to switch on after download: those the user already uses on this device, else all.
    /// Fewer candidates make spoken-language detection more reliable.
    public func suggestedLanguages(preferred: [String] = Locale.preferredLanguages) -> [String] {
        let used = Set(preferred.compactMap { Locale(identifier: $0).language.languageCode?.identifier })
        let matches = languages.filter { code in
            Locale(identifier: code).language.languageCode.map { used.contains($0.identifier) } ?? false
        }
        return matches.isEmpty ? languages : matches
    }

    /// Prefers a pack that is already installed, so asking for a covered language downloads nothing new.
    public static func pack(covering language: String, installed: [Self] = []) -> Self? {
        (installed + all).first { $0.languages.contains(language) }
    }

    public static let all: [Self] = catalog.split(separator: "\n").compactMap(parse)

    static func parse(_ line: Substring) -> Self? {
        let fields = line.split(separator: "|").map(String.init)
        guard fields.count == 4, let bytes = Int(fields[2]) else { return nil }
        return Self(
            id: fields[0],
            languages: fields[1].split(separator: ",").map(String.init),
            model: VoiceModelFile(name: "\(fields[0]).tzf", compressedBytes: bytes, sha256: fields[3])
        )
    }

    /// id | language codes | gzip bytes | gzip SHA-256 in Base64
    static let catalog = """
    am|am|36730123|Uadbbfi9wbHSIAFcWphJSZ3+Y7jhxZt+nU+ld39ruCc=
    ar|ar|31288180|q3fctqF/0rSw0OzxU09rEUerKNurzW5aTENAvdXutOM=
    be|be|36771925|VQx1ouZ/fZqPmilKMNF06j1OaCMDXOeQVYHwNMQG90Q=
    bg-sr-hr-bs-sl-mk|bg,sr,sr_latn,hr,bs,sl,mk|36792910|WggY+IEptMoVpuVoSQEymgVmYdm4uAJdaayLskLZ0Yk=
    bn|bn|35834382|rPZ2zfM7lwcvgyJKWvevEF8aTYbX5Ei2pK/F04fLp5E=
    el|el|35845004|0/hnLBkI0rzDTJLuM7MuqJ3uoMDpRVm5I9W0p/PMI2E=
    en-es-it-pt|en,es,it,pt|32201841|fy3Pzxar0HZ2kpGv9TivpIrghpfB7Gm5DHuYlvKLLiA=
    en-fa|en,fa|30111631|Am7F2p+e7edhnywY4f4nZqOJ3WNo+ZhXLS7cfLnjZBE=
    en-km|en,km|30127841|PJZ+z4UgjvhZ+GEAhN8wa4RPAagvByrtoUE/lgd01ZA=
    en-ru-uk|en,ru,uk|33400935|UhXU5skLnBGfEmeGLYODO6W26pwoxd9Ovv5CZeJvL1M=
    fa|fa|35815690|iNzo+a9V4zfzJYNCIoCAF/5XZKNeWorFI3W0d5gI5x8=
    fr-de|fr,de|32274593|utgkUDriJQq6uQBONuhjdG5UAgngEgCiKUMU4YWmsiY=
    gu-bn-pa-si-or-as|gu,bn,pa,si,or,as|38290793|UZn7iYHtAZcx17qhsHgENgeBS5wQ7nbw73QaRYPZyD0=
    he|he|37799563|3NqCTRN8aQgWeWgDr238yquCvrOh2Th+RGgDsSqi02U=
    hi-mr-ur|hi,mr,ur|31845582|4+lh2w37D8dQi3ABUoCh56rpfVpFiEDKCLfUdeWalO0=
    hu-fi-et|hu,fi,et|37774766|GpdIqJIG4d0NNBEdNunCbmzoERjaklgodgGtyq68o1M=
    id-ms|id,ms|31307736|X03DqaWbT/usPfzvPL1IfBhZyzln84wUAOeoUjCufqw=
    ja|ja|38764152|pFrpzu/YNfRFEpGG0wUWLuQKLHYDssi9di5KUcuzA9c=
    ka-hy|ka,hy|36813389|KJd+qPTa40lo4byPcX3Iw0dz/brZflmRxPo2niLl1zs=
    kk-ky|kk,ky|37766858|mvC8O7SYJNfF4CqfgRGLGdXYmEr3VHmoqxjo4MzHvRI=
    ko|ko|37771646|kGKFAs64iw0G99R6DQHyosW+f/XflABQyKWINzlqJPA=
    ku|ku-Kurmanji,ku-Sorani|36787158|FC4ZhfGVcedXYf7NfUDSfWf2whCQ5CRc3ruyggWwiug=
    lt-lv|lt,lv|36807639|kI2DPienconCD/EUuVZ+RYNtM+t7ea8DffZJkGt9aZE=
    mn|mn|36715471|StDAdKSZby594nqWUEtZZ/tT3CGLHHAcfHs02H9Q8pU=
    my|my|35838550|0N7se4x0Xl9mQkw7mOdF0wCwxfiBNyoEAhbfy9/9p84=
    nl-sv-no-da-is-af|nl,sv,no,da,is,af|38278216|85U+E7mGBxwR/DM65tnKlz/Apn6TZPtSA+SscILo0jQ=
    pl-cs-sk|pl,cs,sk|31813763|Zuz5p7eH6dx36LHrVjV+OPMJEB6oxTGCWzSWH42okf0=
    ro-sq|ro,sq|36809390|Pe0eeiMwzzjrq78VIdkPkatvPDL78BvgCZEPwZBUbZE=
    ta-te-kn-ml|ta,te,kn,ml|38749394|ZQpgLDjDRy8O3HrteUGfoFncG4iH3C5J4jM1A63QSFM=
    tg|tg|36742394|Ni9y1w3za3x9/reLRAFl0sMDVGjcs57tCZeqNx6+L2k=
    th-lo|th,lo|36804870|ApPP6Uo6NEwwg2XjSFcEJ9ZDb3vMc32pYdae7cTCt9g=
    tk|tk|36778359|F8igP5L2qA89IFNv6oG2hbj+gB97IibHZ88PJ/snyWc=
    tr-az|tr,az|31313496|jCTeMmLkYVywc0oyvn6/nkjq3fYNmpv9T5XRa7BpGng=
    tt-ba|tt,ba|37754681|NBfshyznzZ//CTVTSgHXiNBbZtXD4bbITytG0CBEIFI=
    uz|uz-Latn,uz-Cyrl|34192838|KFk+tNlJBwdxYqUIw5U5E+Je4a5+HEmIiBLobkqVVUY=
    vi|vi|36794068|V0NcsMzAOqvVcbFf5VDctUdPerx11Of1Qaqn1c9tJf4=
    yue|yue|39728127|jnzOWu1cVGkwJZu38OtQc7chlMKkA3dbWzDgDDL+wp4=
    zh|zh-Hans|37248428|UzzRzPMPxvTgMI36gfgPAyO6zFGpJ8GFCiTnqOF2u1k=
    """
}
