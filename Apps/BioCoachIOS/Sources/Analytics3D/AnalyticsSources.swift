import SwiftUI

struct AnalyticsSources<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var presented = false

    var body: some View {
        Button("Sources and methodology", systemImage: "info.circle") { presented = true }
            .sheet(isPresented: $presented) {
                NavigationStack {
                    SpindleList { content() }
                        .navigationTitle("Sources and methodology")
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
