#if canImport(WatchConnectivity)
    public import Foundation
    public import WatchConnectivity

    /// Watch-side WatchConnectivity adapter. Live reply when the iPhone is reachable, otherwise a
    /// guaranteed-delivery user-info transfer; the iPhone's receipt closes the loop via `onReceipt`.
    ///
    public final class WatchConnectivityTransport: NSObject, Sendable {
        private let onReceipt: @Sendable (WatchReceiveReceipt) -> Void
        private let onTransferFailed: @Sendable (UUID) -> Void
        private let onHandoff: @Sendable (WatchHandoff) -> Void
        private let onReachable: @Sendable () -> Void

        public init(
            onReceipt: @escaping @Sendable (WatchReceiveReceipt) -> Void,
            onTransferFailed: @escaping @Sendable (UUID) -> Void,
            onHandoff: @escaping @Sendable (WatchHandoff) -> Void,
            onReachable: @escaping @Sendable () -> Void
        ) {
            self.onReceipt = onReceipt
            self.onTransferFailed = onTransferFailed
            self.onHandoff = onHandoff
            self.onReachable = onReachable
            super.init()
        }

        /// Call once at launch. No-op when WatchConnectivity is unsupported (e.g. simulator without a pair).
        public func activate() {
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        public func send(_ envelope: WatchSessionEnvelope) async throws -> WatchTransferOutcome {
            guard WCSession.default.activationState == .activated else {
                throw WatchTransferError.sessionNotActivated
            }
            let data = try envelope.encoded()
            if WCSession.default.isReachable, let receipt = await liveReceipt(for: data) {
                guard receipt.confirmsStorage else {
                    throw WatchTransferError.rejectedByReceiver(receipt.reason ?? receipt.status.rawValue)
                }
                return .delivered
            }
            _ = WCSession.default.transferUserInfo([WatchPayloadKey.envelope: data])
            return .queued
        }

        /// Straight away when the iPhone answers, otherwise queued by watchOS until it can be delivered.
        public func send(_ action: WatchAction) async throws {
            guard WCSession.default.activationState == .activated else {
                throw WatchTransferError.sessionNotActivated
            }
            let data = try PropertyListEncoder().encode(action)
            if WCSession.default.isReachable, await isTaken(data) {
                return
            }
            _ = WCSession.default.transferUserInfo([WatchPayloadKey.action: data])
        }

        private func isTaken(_ action: Data) async -> Bool {
            await withCheckedContinuation { continuation in
                WCSession.default.sendMessage(
                    [WatchPayloadKey.action: action],
                    replyHandler: {
                        continuation.resume(returning: $0[WatchPayloadKey.action] as? Bool == true)
                    },
                    errorHandler: { _ in continuation.resume(returning: false) }
                )
            }
        }

        private func liveReceipt(for data: Data) async -> WatchReceiveReceipt? {
            await withCheckedContinuation { continuation in
                WCSession.default.sendMessageData(
                    data,
                    replyHandler: { reply in
                        continuation.resume(returning: decodeReceipt(reply))
                    },
                    errorHandler: { _ in
                        continuation.resume(returning: nil)
                    }
                )
            }
        }

        public func session(
            _: WCSession,
            activationDidCompleteWith _: WCSessionActivationState,
            error _: (any Error)?
        ) {
            takeHandoff(WCSession.default.receivedApplicationContext)
            onReachable()
        }

        public func sessionReachabilityDidChange(_ session: WCSession) {
            if session.isReachable {
                onReachable()
            }
        }

        public func session(_: WCSession, didReceiveApplicationContext context: [String: Any]) {
            takeHandoff(context)
        }

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
            takeHandoff(userInfo)
            guard
                let data = userInfo[WatchPayloadKey.receipt] as? Data,
                let receipt = decodeReceipt(data)
            else { return }
            onReceipt(receipt)
        }

        private func takeHandoff(_ message: [String: Any]) {
            if let handoff = decodeWatchMessage(WatchHandoff.self, WatchPayloadKey.handoff, in: message) {
                onHandoff(handoff)
            }
        }

        public func session(
            _: WCSession,
            didFinish userInfoTransfer: WCSessionUserInfoTransfer,
            error: (any Error)?
        ) {
            guard
                error != nil,
                let data = userInfoTransfer.userInfo[WatchPayloadKey.envelope] as? Data,
                let envelope = decodeEnvelope(data)
            else { return }
            onTransferFailed(envelope.id)
        }

        #if os(iOS)
            public func sessionDidBecomeInactive(_: WCSession) {}
            public func sessionDidDeactivate(_ session: WCSession) {
                session.activate()
            }
        #endif
    }

    extension WatchConnectivityTransport: WatchSessionTransportProtocol, WCSessionDelegate {}
#endif
