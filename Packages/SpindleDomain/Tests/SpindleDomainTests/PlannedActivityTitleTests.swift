import Foundation
import SpindleDomain
import Testing

@Suite("Calendar titles of planned activities")
struct PlannedActivityTitleTests {
    private func title(_ kind: PlannedActivityKind, custom: String?) -> String {
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        return PlannedActivityBlock(
            activityKind: kind,
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            customTitle: custom
        ).calendarEventTitle
    }

    @Test("Only gym and conditioning blocks use a custom title")
    func customTitles() {
        #expect(title(.gym, custom: "Push day") == "Spindle: Push day")
        #expect(title(.conditioning, custom: "Rowing") == "Spindle: Rowing")
        #expect(title(.walk, custom: "Park") == "Spindle: NEAT Walk")
        #expect(title(.standingBreak, custom: "Stretch") == "Spindle: Standing Break")
    }

    @Test("A missing or empty custom title falls back to the activity", arguments: [nil, ""])
    func plainTitles(custom: String?) {
        #expect(title(.gym, custom: custom) == "Spindle: Gym Session")
        #expect(title(.conditioning, custom: custom) == "Spindle: Conditioning")
    }
}
