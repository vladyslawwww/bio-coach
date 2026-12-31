import SwiftUI

struct SpindleSurfaceCard<Content: View>: View {
    var padding: CGFloat = SpindleSpacing.md
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spindleCardChrome()
    }
}

/// One line about something that just happened or is wrong.
struct SpindleStatusBanner: View {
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
                    .buttonStyle(SpindleTextButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.bannerRetry)
            }
        }
        .foregroundStyle(SpindlePalette.ink)
        .padding(SpindleSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spindleCardChrome(radius: SpindleRadius.chip, sunken: true)
    }
}
