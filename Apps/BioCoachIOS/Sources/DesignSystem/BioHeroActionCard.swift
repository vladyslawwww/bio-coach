import SwiftUI

enum BioArtworkKind: Sendable {
    case morningFocus
    case strengthSession
    case minimumViableSession
    case wellnessBalance
    case weeklyRhythm
    case onboardingWelcome

    var primarySymbol: String {
        switch self {
        case .morningFocus: "sun.horizon.fill"
        case .strengthSession: "dumbbell.fill"
        case .minimumViableSession: "bolt.heart.fill"
        case .wellnessBalance: "leaf.fill"
        case .weeklyRhythm: "calendar.badge.clock"
        case .onboardingWelcome: "sparkles"
        }
    }

    var accent: Color {
        switch self {
        case .morningFocus: BioColor.physique
        case .strengthSession: BioColor.strength
        case .minimumViableSession: BioColor.consistency
        case .wellnessBalance: BioColor.longevity
        case .weeklyRhythm: BioColor.strength
        case .onboardingWelcome: BioColor.readiness
        }
    }

    var secondaryAccent: Color {
        switch self {
        case .morningFocus: BioColor.consistency
        case .strengthSession: BioColor.longevity
        case .minimumViableSession: BioColor.physique
        case .wellnessBalance: BioColor.readiness
        case .weeklyRhythm: BioColor.longevity
        case .onboardingWelcome: BioColor.physique
        }
    }
}

struct BioArtworkSpot: View {
    let kind: BioArtworkKind
    let size: CGFloat

    @Environment(\.bioSensorySafe) private var sensorySafe

    init(kind: BioArtworkKind, size: CGFloat = 68) {
        self.kind = kind
        self.size = size
    }

    var body: some View {
        ZStack {
            Canvas { context, canvasSize in
                let rect = CGRect(origin: .zero, size: canvasSize)
                let primaryOpacity = sensorySafe ? 0.14 : 0.22
                let secondaryOpacity = sensorySafe ? 0.08 : 0.16
                let outerInset = canvasSize.width * 0.06
                let outerCircle = Path(ellipseIn: rect.insetBy(dx: outerInset, dy: outerInset))
                context.fill(outerCircle, with: .color(kind.accent.opacity(primaryOpacity)))

                let orbSize = canvasSize.width * 0.44
                let orbRect = CGRect(
                    x: canvasSize.width - orbSize - outerInset,
                    y: outerInset * 0.5,
                    width: orbSize,
                    height: orbSize
                )
                context.fill(
                    Path(ellipseIn: orbRect),
                    with: .color(kind.secondaryAccent.opacity(secondaryOpacity))
                )

                let ringPath = Path(ellipseIn: rect.insetBy(dx: outerInset * 1.4, dy: outerInset * 1.4))
                context.stroke(
                    ringPath,
                    with: .color(kind.accent.opacity(0.28)),
                    lineWidth: 1.25
                )
            }
            Image(systemName: kind.primarySymbol)
                .resizable()
                .scaledToFit()
                .fontWeight(.semibold)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(kind.accent)
                .frame(width: size * 0.44, height: size * 0.44)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct BioHeroActionCard<Actions: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let artwork: BioArtworkKind
    @ViewBuilder let actions: () -> Actions

    @Environment(\.bioSensorySafe) private var sensorySafe

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.md) {
            HStack(alignment: .top, spacing: BioSpacing.md) {
                VStack(alignment: .leading, spacing: BioSpacing.xs) {
                    Text(eyebrow.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(artwork.accent)
                        .tracking(0.6)
                    Text(title)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                BioArtworkSpot(kind: artwork, size: 64)
            }
            actions()
        }
        .padding(BioSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(
            radius: BioRadius.hero,
            tint: sensorySafe ? nil : artwork.accent
        )
    }
}

struct BioEmptyStateCard<Action: View>: View {
    let title: String
    let message: String
    let artwork: BioArtworkKind
    @ViewBuilder let action: () -> Action

    init(
        title: String,
        message: String,
        artwork: BioArtworkKind,
        @ViewBuilder action: @escaping () -> Action = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.artwork = artwork
        self.action = action
    }

    var body: some View {
        VStack(spacing: BioSpacing.sm) {
            BioArtworkSpot(kind: artwork, size: 72)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            action()
        }
        .padding(BioSpacing.lg)
        .frame(maxWidth: .infinity)
        .bioCardChrome(radius: BioRadius.card)
    }
}
