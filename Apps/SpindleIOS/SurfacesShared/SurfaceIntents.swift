import AppIntents
import SpindleDomain

/// Carries taps outside the app to the code that changes data. The app sets it at launch.
@MainActor
enum SurfaceHandler {
    static var perform: ((SurfaceAction) async throws -> Void)?
    static var changeRest: ((RestChange) async -> Void)?
    static var hideRoutine: (() async -> Void)?
    static var open: ((SpindleLink) -> Void)?
}

enum RestChange {
    case add(seconds: Double)
    case skip
}

enum SurfaceError: Error, CustomLocalizedStringResourceConvertible {
    case appNotReady

    var localizedStringResource: LocalizedStringResource {
        "Spindle could not save that. Open the app and try again."
    }
}

struct FinishStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Finish a step"
    /// Saved data is encrypted while the iPhone is locked, so iOS unlocks it first.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let isDiscoverable = false

    @Parameter(title: "Step") var stepID: String
    @Parameter(title: "Day") var dayID: String

    init() {}

    init(_ step: TodayGlance.Step, dayID: String) {
        stepID = step.id
        self.dayID = dayID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let handler = SurfaceHandler.perform else { throw SurfaceError.appNotReady }
        try await handler(.finishStep(id: stepID, dayID: dayID))
        return .result()
    }
}

struct LogBottleIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log one bottle of water"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Adds one bottle of your usual size to today.")

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let handler = SurfaceHandler.perform else { throw SurfaceError.appNotReady }
        try await handler(.logBottle)
        return .result()
    }
}

struct AddRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Rest 15 seconds more"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await SurfaceHandler.changeRest?(.add(seconds: 15))
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await SurfaceHandler.changeRest?(.skip)
        return .result()
    }
}

struct HideRoutineIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Hide the list for today"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await SurfaceHandler.hideRoutine?()
        return .result()
    }
}

struct OpenTrainingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start training"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SurfaceHandler.open?(.training)
        return .result()
    }
}

struct OpenCoachIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ask Coach"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SurfaceHandler.open?(.coach)
        return .result()
    }
}
