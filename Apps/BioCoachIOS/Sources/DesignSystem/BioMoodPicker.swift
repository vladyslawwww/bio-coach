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

    static let energyScale: [Self] = [
        Self(score: 1, label: "Depleted", systemImage: "battery.0percent", accent: BioColor.slateMist),
        Self(score: 2, label: "Low", systemImage: "battery.25percent", accent: BioColor.readiness),
        Self(score: 3, label: "Steady", systemImage: "battery.50percent", accent: BioColor.longevity),
        Self(score: 4, label: "Strong", systemImage: "battery.75percent", accent: BioColor.consistency),
        Self(score: 5, label: "Charged", systemImage: "bolt.fill", accent: BioColor.physique),
    ]

    static let stressScale: [Self] = [
        Self(score: 1, label: "Calm", systemImage: "leaf.fill", accent: BioColor.longevity),
        Self(score: 2, label: "Mild", systemImage: "wind", accent: BioColor.strength),
        Self(score: 3, label: "Moderate", systemImage: "cloud.fill", accent: BioColor.consistency),
        Self(
            score: 4,
            label: "Tense",
            systemImage: "exclamationmark.triangle.fill",
            accent: BioColor.physique
        ),
        Self(score: 5, label: "High", systemImage: "flame.fill", accent: BioColor.physique),
    ]
}

struct BioMoodPicker: View {
    let title: String
    @Binding var selection: Int
    let options: [BioMoodOption]
    let accessibilityIdentifierPrefix: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectionFeedbackTick = 0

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
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: BioSpacing.xs) {
                    ForEach(options) { option in
                        accessibleMoodRow(option)
                    }
                }
            } else {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: BioSpacing.xs),
                        count: min(options.count, 5)
                    ),
                    spacing: BioSpacing.xs
                ) {
                    ForEach(options) { option in
                        moodChip(option)
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedbackTick) { _, _ in
            !sensorySafe
        }
    }

    private func select(_ option: BioMoodOption) {
        let animation = BioMotion.snappy(
            sensorySafe: sensorySafe,
            reduceMotion: reduceMotion
        )
        withAnimation(animation) {
            selection = option.score
        }
        if !sensorySafe {
            selectionFeedbackTick += 1
        }
    }

    private func moodChip(_ option: BioMoodOption) -> some View {
        let isSelected = selection == option.score
        let button = Button {
            select(option)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: option.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? option.accent : BioColor.slateMist)
                Text(option.label)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
            .bioCardChrome(
                radius: BioRadius.chip,
                tint: isSelected ? option.accent : nil,
                sunken: !isSelected
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel("\(title) \(option.label), \(option.score) of 5")

        return applyIdentifier(button, for: option)
    }

    private func accessibleMoodRow(_ option: BioMoodOption) -> some View {
        let isSelected = selection == option.score
        let button = Button {
            select(option)
        } label: {
            HStack(spacing: BioSpacing.md) {
                Image(systemName: option.systemImage)
                    .font(.callout.weight(.semibold))
                    .bioIconBadge(color: isSelected ? option.accent : BioColor.slateMist, size: 34)
                    .layoutPriority(1)
                Text("\(option.score) · \(option.label)")
                    .font(.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(option.accent)
                }
            }
            .padding(BioSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .bioCardChrome(
                radius: BioRadius.chip,
                tint: isSelected ? option.accent : nil,
                sunken: !isSelected
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel("\(title) \(option.label), \(option.score) of 5")

        return applyIdentifier(button, for: option)
    }

    @ViewBuilder
    private func applyIdentifier(_ button: some View, for option: BioMoodOption) -> some View {
        if let prefix = accessibilityIdentifierPrefix {
            button.accessibilityIdentifier("\(prefix).\(option.score)")
        } else {
            button
        }
    }
}
