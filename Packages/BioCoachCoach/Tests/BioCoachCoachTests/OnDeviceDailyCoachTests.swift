import BioCoachCoach
import Testing

struct OnDeviceDailyCoachTests {
    private let localBrief = OfflineDailyCoach().brief(scores: nil)

    @Test(
        "AC-1 an unavailable or failing model leaves the local action usable",
        arguments: [false, true]
    )
    func localFallback(available: Bool) async {
        let coach = OnDeviceDailyCoach(model: ModelStub(isAvailable: available, fails: true))

        #expect(await coach.explanation(for: localBrief) == nil)
        #expect(localBrief.oneNextAction == "Log how you feel today.")
    }

    @Test("AC-1 an available model explains the selected local action")
    func explanation() async {
        let coach = OnDeviceDailyCoach(model: ModelStub(isAvailable: true, fails: false))

        #expect(await coach.explanation(for: localBrief) == "About: Log how you feel today.")
    }

    @Test("AC-1 an unavailable model is never asked to generate")
    func unavailable() async {
        let coach = OnDeviceDailyCoach(model: ModelStub(isAvailable: false, fails: false))

        #expect(await coach.explanation(for: localBrief) == nil)
    }

    private struct ModelStub: OnDeviceExplanationModel {
        let isAvailable: Bool
        let fails: Bool

        func explain(_ action: String) async throws -> String {
            if fails {
                throw ModelError.generationFailed
            }
            return "About: \(action)"
        }
    }

    private enum ModelError: Error {
        case generationFailed
    }
}
