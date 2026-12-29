import SwiftUI

struct AnalyticsSources<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var presented = false

    var body: some View {
        Button("Sources & Methodology", systemImage: "info.circle") { presented = true }
            .sheet(isPresented: $presented) {
                NavigationStack {
                    List { content() }
                        .navigationTitle("Sources & Methodology")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { presented = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
    }
}
