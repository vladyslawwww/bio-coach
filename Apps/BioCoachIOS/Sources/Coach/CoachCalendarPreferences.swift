import BioCoachCoach
import BioCoachDomain
import Foundation

enum CoachCalendarPreferences {
    static let titlesKey = "coach.calendar.shareEventTitles"
    static let rawHealthKey = "coach.health.shareRawSamples"
    static let photosKey = "coach.photos.shareProgressPhotos"
    private static let openingKey = "coach.calendar.trainingStartMinute"
    private static let closingKey = "coach.calendar.trainingEndMinute"

    static var trainingWindow: Range<Int> {
        let defaults = UserDefaults.standard
        let opening = defaults.object(forKey: openingKey) as? Int ?? 420
        let closing = defaults.object(forKey: closingKey) as? Int ?? 1260
        guard (0 ... 1439).contains(opening), (1 ... 1439).contains(closing), opening < closing else {
            return 420 ..< 1260
        }
        return opening ..< closing
    }

    static func setWindow(_ window: Range<Int>) {
        UserDefaults.standard.set(window.lowerBound, forKey: openingKey)
        UserDefaults.standard.set(window.upperBound, forKey: closingKey)
    }
}

extension BioCoachToolCatalog {
    static let preferredCalendarWindowTool = tool(
        "set_preferred_training_window",
        "Set the local time of day to search for training slots.",
        props: [
            "start_minute": prop("integer", "Opening minute after local midnight, e.g. 420 for 07:00"),
            "end_minute": prop("integer", "Closing minute after local midnight, e.g. 1260 for 21:00"),
        ],
        required: ["start_minute", "end_minute"]
    )
}

extension BioCoachAppToolExecutor {
    func setPreferredTrainingWindow(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        guard
            let start = call.arguments["start_minute"]?.intValue,
            let end = call.arguments["end_minute"]?.intValue,
            (0 ... 1439).contains(start), (1 ... 1439).contains(end), start < end
        else { return errorOutcome(
            tool: call.name,
            message: "Choose an opening and closing minute on the same day."
        ) }
        let previous = CoachCalendarPreferences.trainingWindow
        CoachCalendarPreferences.setWindow(start ..< end)
        return settingChange(call, title: "Updated preferred training window", undo: encodeUndoPayload(
            prefix: "restore_training_window", value: previous
        ))
    }

    func undoTrainingWindow(_ payload: String) -> Bool {
        guard
            let window: Range<Int> = decodeUndoPayload(base64: payload),
            (0 ... 1439).contains(window.lowerBound), (1 ... 1439).contains(window.upperBound),
            !window.isEmpty
        else { return false }
        CoachCalendarPreferences.setWindow(window)
        return true
    }
}
