public import BioCoachDomain
import Foundation

public struct ExerciseGenerationRequest: Equatable, Sendable {
    public let stimulus: TrainingCoverageGroup
    public let availableEquipment: [String]

    public init(stimulus: TrainingCoverageGroup, availableEquipment: [String]) {
        self.stimulus = stimulus
        self.availableEquipment = availableEquipment
    }
}

public struct ExerciseDemoCandidate: Codable, Equatable, Sendable {
    public let exerciseName: String
    public let youtubeURL: String
    public let source: String

    public init(exerciseName: String, youtubeURL: String, source: String) {
        self.exerciseName = exerciseName
        self.youtubeURL = youtubeURL
        self.source = source
    }
}

/// Structured provider result. Demo candidates remain untrusted until an independent verifier matches them.
public struct ExerciseGenerationProposal: Codable, Equatable, Sendable {
    public let name: String
    public let primaryMuscle: String
    public let secondaryMuscles: [String]
    public let equipment: [String]
    public let cues: [String]
    public let stimulus: TrainingCoverageGroup
    public let loadType: TrainingExerciseLoadType
    public let loadEntry: TrainingExerciseLoadEntry
    public let loadIncrementKg: Double
    public let demoCandidates: [ExerciseDemoCandidate]

    private enum CodingKeys: String, CodingKey {
        case name, primaryMuscle, secondaryMuscles, equipment, cues, stimulus, loadType, loadEntry
        case loadIncrementKg, demoCandidates
    }

    public init(
        name: String,
        primaryMuscle: String,
        secondaryMuscles: [String],
        equipment: [String],
        cues: [String],
        stimulus: TrainingCoverageGroup,
        loadType: TrainingExerciseLoadType,
        loadEntry: TrainingExerciseLoadEntry,
        loadIncrementKg: Double,
        demoCandidates: [ExerciseDemoCandidate] = []
    ) {
        self.name = name
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.cues = cues
        self.stimulus = stimulus
        self.loadType = loadType
        self.loadEntry = loadEntry
        self.loadIncrementKg = loadIncrementKg
        self.demoCandidates = demoCandidates
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        primaryMuscle = try values.decode(String.self, forKey: .primaryMuscle)
        secondaryMuscles = try values.decode([String].self, forKey: .secondaryMuscles)
        equipment = try values.decode([String].self, forKey: .equipment)
        cues = try values.decode([String].self, forKey: .cues)
        stimulus = try values.decode(TrainingCoverageGroup.self, forKey: .stimulus)
        loadType = try values.decode(TrainingExerciseLoadType.self, forKey: .loadType)
        loadEntry = try values.decode(TrainingExerciseLoadEntry.self, forKey: .loadEntry)
        loadIncrementKg = try values.decode(Double.self, forKey: .loadIncrementKg)
        demoCandidates = try values
            .decodeIfPresent([ExerciseDemoCandidate].self, forKey: .demoCandidates) ?? []
    }

    public func isSuitable(for request: ExerciseGenerationRequest) -> Bool {
        TrainingExerciseDefinition(
            id: "proposal",
            name: name,
            primaryMuscle: primaryMuscle,
            secondaryMuscles: secondaryMuscles,
            equipment: equipment,
            cues: cues,
            stimulus: stimulus,
            loadType: loadType,
            loadEntry: loadEntry,
            loadIncrementKg: loadIncrementKg
        ).isSuitable(for: request.stimulus, availableEquipment: request.availableEquipment)
    }

    public func definition(id: String, verifiedDemoURL: String? = nil) -> TrainingExerciseDefinition {
        TrainingExerciseDefinition(
            id: id,
            name: name,
            primaryMuscle: primaryMuscle,
            secondaryMuscles: secondaryMuscles,
            equipment: equipment,
            cues: cues,
            stimulus: stimulus,
            loadType: loadType,
            loadEntry: loadEntry,
            loadIncrementKg: loadIncrementKg,
            verifiedDemoURL: verifiedDemoURL
        )
    }
}

public protocol ExerciseGenerationProviderProtocol: Sendable {
    var backendKind: CoachBackendKind { get }
    var exerciseDataCategories: Set<CoachDataCategory> { get }
    func generateExercise(request: ExerciseGenerationRequest) async throws -> ExerciseGenerationProposal
}

public struct ExerciseGenerationOutcome: Equatable, Sendable {
    public let backendKind: CoachBackendKind?
    public let proposal: ExerciseGenerationProposal?

    public init(backendKind: CoachBackendKind?, proposal: ExerciseGenerationProposal?) {
        self.backendKind = backendKind
        self.proposal = proposal
    }
}

public protocol ExerciseDemoVerificationProtocol: Sendable {
    func verifiedDemoURL(
        for exerciseID: String,
        candidates: [ExerciseDemoCandidate],
        preferredSources: [String]
    ) async -> String?
}

/// Synthetic verifier for tests and previews. No network requests are performed.
public struct FixtureExerciseDemoVerifier: ExerciseDemoVerificationProtocol {
    public struct Evidence: Codable, Equatable, Sendable {
        public let exerciseID: String
        public let source: String
        public let youtubeURL: String

        public init(exerciseID: String, source: String, youtubeURL: String) {
            self.exerciseID = exerciseID
            self.source = source
            self.youtubeURL = youtubeURL
        }
    }

    private let evidence: [Evidence]

    public init(evidence: [Evidence]) {
        self.evidence = evidence
    }

    public func verifiedDemoURL(
        for exerciseID: String,
        candidates: [ExerciseDemoCandidate],
        preferredSources: [String]
    ) async -> String? {
        let matches = evidence.filter { $0.exerciseID == exerciseID && Self.isYouTube($0.youtubeURL) }
        for source in preferredSources {
            if let match = matches.first(where: { $0.source == source }) {
                return match.youtubeURL
            }
        }
        for candidate in candidates {
            guard Self.isYouTube(candidate.youtubeURL) else { continue }
            if let match = matches.first(where: {
                $0.source == candidate.source && $0.youtubeURL == candidate.youtubeURL
            }) {
                return match.youtubeURL
            }
        }
        return nil
    }

    private static func isYouTube(_ value: String) -> Bool {
        guard
            let components = URLComponents(string: value),
            components.scheme == "https" else { return false }
        return ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"].contains(components.host ?? "")
    }
}
