/// Reports a barcode once while it stays in view, so an open camera does not add the same product every
/// frame.
public struct BarcodeGate: Sendable {
    /// How long a code must be out of view before it counts as shown again.
    public static let absence: Duration = .seconds(1)

    /// By digits, because one product can carry its number in two symbologies.
    private var lastSeen: [String: ContinuousClock.Instant] = [:]

    public init() {}

    /// Codes in this frame that were not already in view.
    public mutating func admit(
        _ codes: [ScannedBarcode],
        at now: ContinuousClock.Instant
    ) -> [ScannedBarcode] {
        lastSeen = lastSeen.filter { now - $0.value < Self.absence }
        var fresh: [ScannedBarcode] = []
        for code in codes where lastSeen.updateValue(now, forKey: code.digits) == nil {
            fresh.append(code)
        }
        return fresh
    }

    /// Forgets what was in view, so the next frame reports it again.
    public mutating func reset() {
        lastSeen = [:]
    }
}
