import SwiftUI

/// The screen's one filled button, for a bottom safe area inset so that it stays above the keyboard.
struct FoodButton: View {
    let title: String
    let isDisabled: Bool
    /// Why it did not work. Above the button, where the last tap was.
    var problem: String?
    let action: () -> Void

    var body: some View {
        VStack(spacing: SpindleSpacing.xs) {
            if let problem {
                Text(problem)
                    .font(.callout)
                    .foregroundStyle(SpindlePalette.ink)
                    .padding(SpindleSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: .rect(cornerRadius: SpindleRadius.card))
                    .contentShape(.rect(cornerRadius: SpindleRadius.card))
                    .onTapGesture {}
                    .onChange(of: problem, initial: true) {
                        AccessibilityNotification.Announcement(problem).post()
                    }
            }
            Button(title, action: action)
                .buttonStyle(SpindlePrimaryButtonStyle())
                .disabled(isDisabled)
        }
        .padding(.horizontal, SpindleSpacing.md)
        .padding(.vertical, SpindleSpacing.xs)
    }
}
