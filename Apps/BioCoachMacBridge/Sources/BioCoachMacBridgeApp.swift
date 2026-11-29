import BioCoachCoach
import Foundation
import Security
import SwiftUI

/// Executes the user's locally installed CLI directly without invoking a shell.
struct DirectCLIMacBridgeRunner: MacBridgeRunner {
    func run(tool: MacBridgeTool, prompt: String) async throws -> String {
        let executablePath = switch tool {
        case .claude: "/usr/local/bin/claude"
        case .codex: "/usr/local/bin/codex"
        }
        guard FileManager.default.isExecutableFile(atPath: executablePath) else {
            throw MacBridgeError.requestFailed
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = tool == .claude ? ["-p", prompt] : ["exec", prompt]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw MacBridgeError.requestFailed
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        guard data.count <= MacBridgeService.maximumResponseByteCount else {
            throw MacBridgeError.responseTooLarge
        }
        guard let output = String(data: data, encoding: .utf8) else {
            throw MacBridgeError.invalidResponse
        }
        return output
    }
}

@main
struct BioCoachMacBridgeApp: App {
    @State private var selectedTool: MacBridgeTool = .claude
    @State private var statusText = "Ready for authenticated pairing"

    var body: some Scene {
        MenuBarExtra("Bio-Coach Bridge", systemImage: "figure.strengthtraining.traditional") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Backend: \(CoachBackendKind.macCompanionBridge.rawValue)")
                    .font(.headline)
                Picker("CLI Tool", selection: $selectedTool) {
                    Text("Claude").tag(MacBridgeTool.claude)
                    Text("Codex").tag(MacBridgeTool.codex)
                }
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Divider()
                Button("Generate 32-Byte Pairing Secret") {
                    statusText = generatePairingSecret()
                }
            }
            .padding()
        }
    }

    private func generatePairingSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            return "Could not generate secure random secret."
        }
        let secret = Data(bytes).base64EncodedString()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "dev.biocoach.macbridge",
            kSecAttrAccount as String: "pairing-secret",
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(secret.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            return "Could not store secret in Keychain."
        }
        return "Pairing secret stored in Keychain (\(secret.count) chars)."
    }
}
