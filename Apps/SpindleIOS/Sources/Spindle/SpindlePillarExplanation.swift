import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// "What is Food?": what it is, why it matters and what fills it, then answers to what people ask. Open on
/// the
/// first visit, folded after that.
struct SpindlePillarExplanation: View {
    let pillar: PillarKind
    let explanation: PillarExplanation
    let askClew: (String) -> Void
    @AppStorage private var wasSeen: Bool
    @State private var isOpen: Bool?
    @State private var openAnswer: String?

    init(pillar: PillarKind, goal: PillarGoalThresholds, askClew: @escaping (String) -> Void) {
        self.pillar = pillar
        explanation = PillarExplanation(pillar, goal: goal)
        self.askClew = askClew
        _wasSeen = AppStorage(wrappedValue: false, "spindle.explained.\(pillar.rawValue)")
    }

    private var open: Binding<Bool> {
        Binding(get: { isOpen ?? !wasSeen }, set: { isOpen = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SpindleDisclosureRow(title: "What is \(pillar.title)?", isOpen: open)
                .accessibilityIdentifier(AccessibilityID.strandExplanation)
            if open.wrappedValue {
                VStack(alignment: .leading, spacing: SpindleSpacing.md) {
                    meaning
                    fills
                    questions
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, SpindleSpacing.sm)
            }
        }
        .onAppear {
            // Kept open for this visit, and folded on the next.
            isOpen = isOpen ?? !wasSeen
            wasSeen = true
        }
    }

    private var meaning: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text(explanation.what)
            Text(explanation.why)
            if let study = explanation.study {
                Link("Read the study", destination: study)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
    }

    private var fills: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text("What fills it").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(explanation.fills) { fill in
                Text("""
                \(Text(fill.name).fontWeight(.semibold).foregroundStyle(SpindlePillar(kind: pillar).color)): \
                \(fill.rule)
                """)
            }
        }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Is anything unclear?").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(explanation.answers) { item in
                SpindleDisclosureRow(title: item.question, weight: .regular, isOpen: Binding(
                    get: { openAnswer == item.id }, set: { openAnswer = $0 ? item.id : nil }
                ))
                .accessibilityIdentifier(AccessibilityID.strandQuestion)
                if openAnswer == item.id {
                    Text(item.answer).foregroundStyle(SpindlePalette.inkMuted).padding(
                        .bottom,
                        SpindleSpacing.sm
                    )
                }
            }
            Button("Ask Clew something else") { askClew("About \(pillar.title) in Spindle: ") }
                .buttonStyle(SpindleSecondaryButtonStyle())
                .padding(.top, SpindleSpacing.xs)
                .accessibilityIdentifier(AccessibilityID.strandAskMeaning)
        }
    }
}
