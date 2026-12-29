import BioCoachPersistence
import Foundation
import Testing

@Suite("AC-7 Local competition selection")
@MainActor
struct CompetitionBookmarkTests {
    @Test("Reopen, replace and clear the reference without stale undo replacing a newer selection")
    func selectionLifecycle() throws {
        let suite = "competition-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CompetitionBookmark(defaults: defaults)
        #expect(store.reference == nil)
        #expect(store.replace("a3d94123-1", ifCurrent: nil))
        let reopened = try CompetitionBookmark(defaults: #require(UserDefaults(suiteName: suite)))
        #expect(reopened.reference == "a3d94123-1")
        #expect(reopened.replace("a3d94123-2", ifCurrent: "a3d94123-1"))
        #expect(!store.replace(nil, ifCurrent: "a3d94123-1"))
        #expect(store.reference == "a3d94123-2")
        #expect(store.replace(nil, ifCurrent: "a3d94123-2"))
        #expect(defaults.object(forKey: CompetitionBookmark.key) == nil)
        #expect(reopened.reference == nil)
    }
}
