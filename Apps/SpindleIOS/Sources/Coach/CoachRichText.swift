import SwiftUI

struct CoachRichText: View {
    let source: String
    var isStreaming = false
    @State private var selectedHTML: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case let .text(value):
                    inline(value)
                case let .heading(value, level):
                    inline(value)
                        .font(level < 3 ? .title3.bold() : .headline)
                        .accessibilityAddTraits(.isHeader)
                case let .code(value, language):
                    code(value, language: language)
                case let .table(rows):
                    table(rows)
                case .divider:
                    Divider()
                }
            }
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in
            url.scheme?.lowercased() == "https" ? .systemAction : .discarded
        })
        .sheet(isPresented: Binding(
            get: { selectedHTML != nil },
            set: {
                if !$0 {
                    selectedHTML = nil
                }
            }
        )) {
            if let selectedHTML {
                CoachHTMLPreview(html: selectedHTML)
            }
        }
    }

    private func inline(_ value: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        do { return try Text(AttributedString(markdown: value, options: options)) } catch {
            return Text(value)
        }
    }

    private func code(_ value: String, language: String) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            if language.lowercased() == "html", !isStreaming {
                Button("Preview HTML", systemImage: "doc.richtext") { selectedHTML = value }
                    .buttonStyle(.bordered)
            }
            ScrollView(.horizontal) {
                Text(value)
                    .font(.system(.callout, design: .monospaced))
                    .padding(SpindleSpacing.sm)
            }
            .background(SpindlePalette.surfaceSunken, in: .rect(cornerRadius: 8))
        }
    }

    private func table(_ rows: [[String]]) -> some View {
        ScrollView(.horizontal) {
            Grid(
                alignment: .topLeading,
                horizontalSpacing: SpindleSpacing.md,
                verticalSpacing: SpindleSpacing.xs
            ) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, value in
                            inline(value)
                                .font(index == 0 ? .callout.bold() : .callout)
                                .frame(maxWidth: 280, alignment: .leading)
                        }
                    }
                    if index == 0 {
                        Divider()
                    }
                }
            }
            .padding(SpindleSpacing.xs)
        }
    }
}
