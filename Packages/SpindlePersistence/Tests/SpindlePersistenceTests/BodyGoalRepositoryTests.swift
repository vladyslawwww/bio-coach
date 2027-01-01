import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

struct BodyGoalRepositoryTests {
    @Test(
        "A goal is saved, replaced only when nothing else changed it, and cleared",
        arguments: [true, false]
    )
    func replaceAndClear(onDisk: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "body-goal-\(UUID().uuidString)")
        defer {
            if onDisk {
                #expect(throws: Never.self) { try FileManager.default.removeItem(at: folder) }
            }
        }
        let repository = BodyGoalRepository(file: onDisk ? folder.appending(path: "goal.json") : nil)
        let goal = try BodyGoal(
            measure: .weight,
            start: 82,
            startedOn: Date(timeIntervalSince1970: 1000),
            target: 78,
            pacePerWeek: 0.5
        )
        #expect(try await repository.load() == nil)
        #expect(try await repository.replace(goal, ifCurrent: nil))
        #expect(try await repository.load() == goal)
        #expect(try await !repository.replace(nil, ifCurrent: nil))
        #expect(try await repository.replace(nil, ifCurrent: goal))
        #expect(try await repository.load() == nil)
    }
}
