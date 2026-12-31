import SwiftUI

/// Sets done out of sets planned, in words first and as threads second.
struct SpindleSetProgress: View {
    let done: Int
    let planned: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(done >= planned ? "All \(planned) sets done" : "\(done) of \(planned) sets done")
                .font(SpindleType.display(.title3))
                .foregroundStyle(SpindleColor.ink)
            HStack(spacing: 5) {
                ForEach(0 ..< planned, id: \.self) { index in
                    SpindleThreadShape(progress: index < done ? 1 : 0)
                        .fill(SpindleColor.strength)
                        .frame(height: 10)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(planned) sets done")
    }
}
