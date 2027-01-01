#if canImport(WatchConnectivity)
    public import Foundation
    public import WatchConnectivity

    private struct WatchMessageReply<Answer>: Sendable {
        /// WatchConnectivity permits asynchronous replies. The receive task calls this handler once.
        nonisolated(unsafe) let send: (Answer) -> Void
    }

    /// The iPhone's side. Create and activate it at launch, because the Watch can start the app with no
    /// window open.
    public final class WatchConnectivityReceiver: NSObject, Sendable {
        private let inbox: WatchInbox
        private let onReady: @Sendable () -> Void

        /// - Parameter onReady: Called when a Watch can be reached, to send it the day.
        public init(inbox: WatchInbox, onReady: @escaping @Sendable () -> Void) {
            self.inbox = inbox
            self.onReady = onReady
            super.init()
        }

        public func activate() {
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        /// Saves what arrived while the iPhone was locked.
        public func retry() async {
            await inbox.retry().forEach(Self.send)
            onReady()
        }

        private static func send(_ receipt: WatchReceiveReceipt) {
            if let encoded = encodeReceipt(receipt) {
                _ = WCSession.default.transferUserInfo([WatchPayloadKey.receipt: encoded])
            }
        }

        public func session(
            _: WCSession,
            activationDidCompleteWith _: WCSessionActivationState,
            error _: (any Error)?
        ) {
            onReady()
        }

        public func session(
            _: WCSession,
            didReceiveMessageData messageData: Data,
            replyHandler: @escaping (Data) -> Void
        ) {
            let reply = WatchMessageReply(send: replyHandler)
            let inbox = inbox
            Task {
                let receipt = await inbox.receiveSession(messageData)
                reply.send(encodeReceipt(receipt) ?? Data())
            }
        }

        public func session(
            _: WCSession,
            didReceiveMessage message: [String: Any],
            replyHandler: @escaping ([String: Any]) -> Void
        ) {
            let reply = WatchMessageReply(send: replyHandler)
            let action = decodeWatchMessage(WatchAction.self, WatchPayloadKey.action, in: message)
            Task {
                await reply.send([WatchPayloadKey.action: keep(action)])
                await performHeld()
            }
        }

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
            let action = decodeWatchMessage(WatchAction.self, WatchPayloadKey.action, in: userInfo)
            let envelope = userInfo[WatchPayloadKey.envelope] as? Data
            Task {
                if await keep(action) {
                    await performHeld()
                }
                if let envelope {
                    await Self.send(inbox.receiveSession(envelope))
                }
            }
        }

        /// The day then goes back with these taps confirmed.
        private func performHeld() async {
            await inbox.performHeld()
            onReady()
        }

        private func keep(_ action: WatchAction?) async -> Bool {
            guard let action else { return false }
            do {
                try await inbox.receive(action)
                return true
            } catch {
                wcLogger.error("Could not keep a tap from the Watch")
                return false
            }
        }

        #if os(iOS)
            /// Replaces the last message. Waking a watch face is rationed by iOS, so ask only when the
            /// day changed.
            /// - Returns: False when no Watch took it.
            public func send(_ handoff: WatchHandoff, wakingWatchFace: Bool) -> Bool {
                let session = WCSession.default
                guard session.activationState == .activated, session.isWatchAppInstalled else {
                    return false
                }
                do {
                    let message = try [WatchPayloadKey.handoff: PropertyListEncoder().encode(handoff)]
                    try session.updateApplicationContext(message)
                    if wakingWatchFace, session.isComplicationEnabled {
                        _ = session.transferCurrentComplicationUserInfo(message)
                    }
                    return true
                } catch {
                    wcLogger.error("Could not send the day to the Watch")
                    return false
                }
            }

            public func sessionWatchStateDidChange(_: WCSession) {
                onReady()
            }

            public func sessionDidBecomeInactive(_: WCSession) {}
            public func sessionDidDeactivate(_ session: WCSession) {
                session.activate()
            }
        #endif
    }

    extension WatchConnectivityReceiver: WCSessionDelegate {}
#endif
