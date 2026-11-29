import BioCoachCoach
import Foundation
import Network
import SwiftUI

@MainActor
@Observable
final class MacBridgeControl {
    private(set) var token: String?
    private(set) var status = "Stopped"
    private(set) var isSavingToken = false
    private var server: MacBridgeHTTPServer?
    private var serverID: UUID?
    private let secrets = KeychainSecretStore.shared

    var isStarted: Bool {
        server != nil
    }

    func loadToken() async {
        guard token == nil, !isSavingToken else { return }
        isSavingToken = true
        defer { isSavingToken = false }
        do {
            if let saved = try await secrets.readSecret(forKey: MacBridgeService.serverTokenKey) {
                token = saved
            } else {
                try await saveNewToken()
            }
        } catch {
            status = "Could not load a pairing token from Keychain."
        }
    }

    func rotateToken() async {
        guard !isSavingToken else { return }
        stop()
        isSavingToken = true
        defer { isSavingToken = false }
        do {
            try await saveNewToken()
        } catch {
            status = "Could not replace the pairing token in Keychain."
        }
    }

    func start() {
        guard server == nil, token != nil, !isSavingToken else { return }
        guard let runner = ClaudeBridgeRunner.installed() else {
            status = "Claude Code was not found. Install it and sign in on this Mac."
            return
        }
        let id = UUID()
        let service = MacBridgeService(secrets: secrets, runner: runner)
        status = "Starting…"
        do {
            server = try MacBridgeHTTPServer(service: service) { [weak self] state in
                Task { @MainActor in self?.update(state, id: id) }
            }
            serverID = id
        } catch {
            status = "Could not start Mac Bridge on port 8765."
        }
    }

    func stop() {
        serverID = nil
        server?.stop()
        server = nil
        status = "Stopped"
    }

    private func update(_ state: NWListener.State, id: UUID) {
        guard id == serverID else { return }
        switch state {
        case .ready: status = "Listening on 127.0.0.1:8765"
        case .waiting, .failed:
            stop()
            status = "Could not listen on port 8765. Check whether it is in use."
        default: break
        }
    }

    private func saveNewToken() async throws {
        let value = MacBridgeService.newToken()
        try await secrets.saveSecret(value, forKey: MacBridgeService.serverTokenKey)
        token = value
        status = "Stopped"
    }
}
