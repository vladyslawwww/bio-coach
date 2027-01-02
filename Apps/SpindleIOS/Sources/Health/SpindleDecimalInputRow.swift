import SwiftUI

/// Shared right-aligned decimal input row for focused health logging sheets.
struct SpindleDecimalInputRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Text(label).accessibilityHidden(true)
            Spacer()
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
                .focused($isFocused)
                .accessibilityLabel(label)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}
