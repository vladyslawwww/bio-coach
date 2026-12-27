import SwiftUI

struct BioSurfaceCard<Content: View>: View {
    let tint: Color?
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(
        tint: Color? = nil,
        padding: CGFloat = BioSpacing.md,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.tint = tint
        self.padding = padding
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(radius: BioRadius.card, tint: tint)
    }
}

struct BioStatusBanner: View {
    let message: String
    let systemImage: String
    let accent: Color

    init(
        message: String,
        systemImage: String = "info.circle.fill",
        accent: Color = BioColor.longevity
    ) {
        self.message = message
        self.systemImage = systemImage
        self.accent = accent
    }

    var body: some View {
        HStack(alignment: .center, spacing: BioSpacing.sm) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .bioIconBadge(color: accent, size: 30)
            Text(message)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(BioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(radius: BioRadius.chip, tint: accent, sunken: true)
    }
}

struct BioDisclosureCard<Content: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let accent: Color
    @Binding var isExpanded: Bool
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe

    init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        accent: Color = BioColor.slateMist,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accent = accent
        _isExpanded = isExpanded
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                let animation = BioMotion.snappy(
                    sensorySafe: sensorySafe,
                    reduceMotion: reduceMotion
                )
                withAnimation(animation) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: BioSpacing.sm) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .bioIconBadge(color: accent, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(BioSpacing.md)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .padding(.horizontal, BioSpacing.md)
                VStack(alignment: .leading, spacing: BioSpacing.sm) {
                    content()
                }
                .padding(BioSpacing.md)
            }
        }
        .bioCardChrome(radius: BioRadius.card)
    }
}
