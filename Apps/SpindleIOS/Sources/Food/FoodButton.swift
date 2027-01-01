import SwiftUI

/// The screen's one filled button, for a bottom safe area inset so that it stays above the keyboard.
struct FoodButton: View {
    let title: String
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(SpindlePrimaryButtonStyle())
            .disabled(isDisabled)
            .padding(.horizontal, SpindleSpacing.md)
            .padding(.vertical, SpindleSpacing.xs)
    }
}
