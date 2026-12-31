import SwiftUI

/// Sets done, in words first and as threads second. Without a plan it only counts.
struct SpindleSetProgress: View {
    let done: Int
    let planned: Int?

    private var words: String {
        guard let planned else {
            return done == 0 ? "No sets yet" : "\(done) \(done == 1 ? "set" : "sets") logged"
        }
        return done >= planned ? "All \(planned) sets done" : "\(done) of \(planned) sets done"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(words)
                .font(SpindleType.display(.title3))
                .foregroundStyle(SpindleColor.ink)
            HStack(spacing: 5) {
                ForEach(0 ..< max(1, planned ?? done), id: \.self) { index in
                    SpindleThreadShape(progress: index < done ? 1 : 0)
                        .fill(SpindleColor.strength)
                        .frame(height: 10)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
}
