import SwiftUI

struct BioSurfaceCard<Content: View>: View {
    var padding: CGFloat = BioSpacing.md
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome()
    }
}

/// One line about something that just happened or is wrong.
struct BioStatusBanner: View {
    let message: String
    var systemImage = "info.circle"
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label {
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: systemImage).fontWeight(.semibold)
            }
            if let retry {
                Button("Try again", action: retry)
                    .font(.callout.weight(.semibold))
                    .underline()
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.bannerRetry)
            }
        }
        .foregroundStyle(BioColor.ink)
        .padding(BioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(radius: BioRadius.chip, sunken: true)
    }
}
