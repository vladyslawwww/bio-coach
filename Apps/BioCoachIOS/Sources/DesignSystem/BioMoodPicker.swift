import SwiftUI

struct BioMoodOption: Identifiable, Sendable {
    let score: Int
    let label: String
    let systemImage: String
    let accent: Color

    var id: Int {
        score
    }

    static let moodScale: [Self] = [
        Self(score: 1, label: "Drained", systemImage: "cloud.rain.fill", accent: BioColor.slateMist),
        Self(score: 2, label: "Low", systemImage: "cloud.fill", accent: BioColor.readiness),
        Self(score: 3, label: "Steady", systemImage: "cloud.sun.fill", accent: BioColor.longevity),
        Self(score: 4, label: "Good", systemImage: "sun.max.fill", accent: BioColor.consistency),
        Self(score: 5, label: "Bright", systemImage: "sparkles", accent: BioColor.physique),
    ]
}

struct BioMoodPicker: View {
    let title: String
    @Binding var selection: Int
    let options: [BioMoodOption]
    let accessibilityIdentifierPrefix: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe

    init(
        title: String,
        selection: Binding<Int>,
        options: [BioMoodOption] = BioMoodOption.moodScale,
        accessibilityIdentifierPrefix: String? = nil
    ) {
        self.title = title
        _selection = selection
        self.options = options
        self.accessibilityIdentifierPrefix = accessibilityIdentifierPrefix
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            HStack(spacing: BioSpacing.xs) {
                ForEach(options) { option in
                    moodChip(option)
                }
            }
        }
    }

    private func moodChip(_ option: BioMoodOption) -> some View {
        let isSelected = selection == option.score
        let button = Button {
            let animation = BioMotion.snappy(
                sensorySafe: sensorySafe,
                reduceMotion: reduceMotion
            )
            withAnimation(animation) {
                selection = option.score
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: option.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? option.accent : BioColor.slateMist)
                Text(option.label)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.vertical, 6)
            .bioCardChrome(
                radius: BioRadius.chip,
                tint: isSelected ? option.accent : nil,
                sunken: !isSelected
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel("\(title) \(option.label), \(option.score) of 5")

        return Group {
            if let prefix = accessibilityIdentifierPrefix {
                button.accessibilityIdentifier("\(prefix).\(option.score)")
            } else {
                button
            }
        }
    }
}
