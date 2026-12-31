public import BioCoachDomain
public import Foundation

public extension BYOKHarnessAgent {
    func savedActions(in checkpoint: Data) throws -> [CoachToolActionRecord] {
        try JSONDecoder().decode(Checkpoint.self, from: checkpoint).actions
    }

    func appliedSteeringIDs(in checkpoint: Data) throws -> Set<UUID> {
        try JSONDecoder().decode(Checkpoint.self, from: checkpoint).appliedSteering
    }

    static func emptyCheckpoint(platform: BYOKPlatform, model: String) throws -> Data {
        let config = BYOKHarnessConfig(platform: platform, model: model, apiKey: "placeholder")
        guard let url = config.endpointURL() else { throw BYOKCoachError.invalidEndpoint }
        let context = StepContext(config: config, url: url, systemPrompt: "", tools: [])
        return try JSONEncoder().encode(Checkpoint(context: context, messages: []))
    }
}
