#if canImport(WatchConnectivity)
    import Foundation
    import OSLog

    let wcLogger = Logger(
        subsystem: "io.github.vladyslawwww.spindle.sync",
        category: "watch-connectivity"
    )

    func decodeReceipt(_ data: Data) -> WatchReceiveReceipt? {
        do {
            return try WatchReceiveReceipt.decode(data)
        } catch {
            wcLogger.error("Dropped undecodable receipt")
            return nil
        }
    }

    func decodeEnvelope(_ data: Data) -> WatchSessionEnvelope? {
        do {
            return try WatchSessionEnvelope.decode(data)
        } catch {
            wcLogger.error("Dropped undecodable envelope")
            return nil
        }
    }

    func encodeReceipt(_ receipt: WatchReceiveReceipt) -> Data? {
        do {
            return try receipt.encoded()
        } catch {
            wcLogger.error("Could not encode receipt")
            return nil
        }
    }

    enum WatchPayloadKey {
        static let envelope = "spindle.watch.envelope"
        static let receipt = "spindle.watch.receipt"
        static let action = "spindle.watch.action"
        static let handoff = "spindle.watch.handoff"
    }

    func decodeWatchMessage<Value: Decodable>(
        _ type: Value.Type,
        _ key: String,
        in message: [String: Any]
    ) -> Value? {
        guard let data = message[key] as? Data else { return nil }
        do {
            return try PropertyListDecoder().decode(type, from: data)
        } catch {
            wcLogger.error("Dropped an unreadable message")
            return nil
        }
    }
#endif
