import SwiftUI
import WebKit

struct CoachHTMLPreview: View {
    let html: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StaticHTML(html: html)
                .navigationTitle("HTML preview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }
    }

    private struct StaticHTML: UIViewRepresentable {
        let html: String

        func makeCoordinator() -> NavigationPolicy {
            NavigationPolicy()
        }

        func makeUIView(context: Context) -> WKWebView {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            configuration.defaultWebpagePreferences.allowsContentJavaScript = false
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.navigationDelegate = context.coordinator
            view.loadHTMLString("""
            <!doctype html><meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; base-uri 'none';
            style-src 'unsafe-inline'; img-src data:; form-action 'none'; frame-src 'none'">
            <style>
            :root { color-scheme: light dark; font: -apple-system-body; }
            body { margin: 1rem; overflow-wrap: anywhere; }
            img { max-width: 100%; }
            </style>
            \(html)
            """, baseURL: nil)
            return view
        }

        func updateUIView(_ uiView: WKWebView, context: Context) {}
    }

    private final class NavigationPolicy: NSObject, WKNavigationDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
    }
}
