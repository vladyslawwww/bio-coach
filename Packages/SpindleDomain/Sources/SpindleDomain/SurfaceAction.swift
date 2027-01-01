/// What a tap outside the app can ask for.
public enum SurfaceAction: Codable, Equatable, Sendable {
    /// Finishes a step, only on the day it was shown for.
    case finishStep(id: String, dayID: String)
    case logBottle
}
