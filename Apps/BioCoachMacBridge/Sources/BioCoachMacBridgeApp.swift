import SwiftUI

@main
struct BioCoachMacBridgeApp: App {
    @State private var bridge = MacBridgeControl()

    var body: some Scene {
        MenuBarExtra("Bio-Coach Bridge", systemImage: "figure.strengthtraining.traditional") {
            MacBridgeMenu(bridge: bridge)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MacBridgeMenu: View {
    let bridge: MacBridgeControl
    @State private var showsToken = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mac Bridge")
                .font(.headline)
            Text(bridge.status)
            Text(
                "Sign in to Claude Code. Pair your iPhone through a private HTTPS proxy to port 8765."
            )
            .foregroundStyle(.secondary)
            if let token = bridge.token {
                Toggle("Show Pairing Token", isOn: $showsToken)
                if showsToken {
                    Text(token)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                Button("Replace Pairing Token") {
                    showsToken = false
                    Task { await bridge.rotateToken() }
                }
                .disabled(bridge.isSavingToken)
            }
            if bridge.isStarted {
                Button("Stop Bridge") { bridge.stop() }
            } else {
                Button("Start Bridge") { bridge.start() }
                    .disabled(bridge.token == nil || bridge.isSavingToken)
            }
        }
        .padding()
        .frame(width: 340)
        .task { await bridge.loadToken() }
    }
}
