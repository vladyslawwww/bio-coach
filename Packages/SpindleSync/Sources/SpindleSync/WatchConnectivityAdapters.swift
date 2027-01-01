#if canImport(WatchConnectivity)
    public import Foundation
    import OSLog
    public import WatchConnectivity

    private let wcLogger = Logger(
        subsystem: "io.github.vladyslawwww.spindle.sync",
        category: "watch-connectivity"
    )

    private func decodeReceipt(_ data: Data) -> WatchReceiveReceipt? {
        do {
            return try WatchReceiveReceipt.decode(data)
        } catch {
            wcLogger.error("Dropped undecodable receipt")
            return nil
        }
    }

    private func decodeEnvelope(_ data: Data) -> WatchSessionEnvelope? {
        do {
            return try WatchSessionEnvelope.decode(data)
        } catch {
            wcLogger.error("Dropped undecodable envelope")
            return nil
        }
    }

    private func encodeReceipt(_ receipt: WatchReceiveReceipt) -> Data? {
        do {
            return try receipt.encoded()
        } catch {
            wcLogger.error("Could not encode receipt")
            return nil
        }
    }

    private enum WatchPayloadKey {
        static let envelope = "spindle.watch.envelope"
        static let receipt = "spindle.watch.receipt"
    }

    /// Watch-side WatchConnectivity adapter. Live reply when the iPhone is reachable, otherwise a
    /// guaranteed-delivery user-info transfer; the iPhone's receipt closes the loop via `onReceipt`.
    ///
    public final class WatchConnectivityTransport: NSObject, Sendable {
        private let onReceipt: @Sendable (WatchReceiveReceipt) -> Void
        private let onTransferFailed: @Sendable (UUID) -> Void

        public init(
            onReceipt: @escaping @Sendable (WatchReceiveReceipt) -> Void,
            onTransferFailed: @escaping @Sendable (UUID) -> Void
        ) {
            self.onReceipt = onReceipt
            self.onTransferFailed = onTransferFailed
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
        ) {}

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
            guard
                let data = userInfo[WatchPayloadKey.receipt] as? Data,
                let receipt = decodeReceipt(data)
            else { return }
            onReceipt(receipt)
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

    private struct WatchMessageReply: Sendable {
        /// WatchConnectivity permits asynchronous replies. The receive task calls this handler once.
        nonisolated(unsafe) let send: (Data) -> Void
    }

    /// iPhone-side adapter. Forwards payloads to any `WatchSessionReceiving`, so the parent only wires
    /// `WatchConnectivityReceiver(receiver: WatchSessionIngestor(sink: ...)).activate()`.
    public final class WatchConnectivityReceiver: NSObject, Sendable {
        private let receiver: any WatchSessionReceiving

        public init(receiver: any WatchSessionReceiving) {
            self.receiver = receiver
            super.init()
        }

        public func activate() {
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        public func session(
            _: WCSession,
            activationDidCompleteWith _: WCSessionActivationState,
            error _: (any Error)?
        ) {}

        public func session(
            _: WCSession,
            didReceiveMessageData messageData: Data,
            replyHandler: @escaping (Data) -> Void
        ) {
            let reply = WatchMessageReply(send: replyHandler)
            let receiver = receiver
            Task {
                let receipt = await receiver.receive(messageData)
                reply.send(encodeReceipt(receipt) ?? Data())
            }
        }

        public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
            guard let data = userInfo[WatchPayloadKey.envelope] as? Data else { return }
            let receiver = receiver
            Task {
                let receipt = await receiver.receive(data)
                if let encoded = encodeReceipt(receipt) {
                    _ = WCSession.default.transferUserInfo([WatchPayloadKey.receipt: encoded])
                }
            }
        }

        #if os(iOS)
            public func sessionDidBecomeInactive(_: WCSession) {}
            public func sessionDidDeactivate(_ session: WCSession) {
                session.activate()
            }
        #endif
    }

    extension WatchConnectivityTransport: WatchSessionTransportProtocol, WCSessionDelegate {}

    extension WatchConnectivityReceiver: WCSessionDelegate {}
#endif
