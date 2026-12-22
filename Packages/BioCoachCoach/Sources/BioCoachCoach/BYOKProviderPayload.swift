import BioCoachDomain
import Foundation

extension BYOKPlatform {
    func exerciseRequestBody(context: String) throws -> Data {
        let instructions = "Create an exercise that matches the requested stimulus and available equipment. "
            + "Return all schema fields. Use an empty demoCandidates array when none are available. "
            + "Do not claim any demo is verified. "
            + "Use only the requested equipment and do not make medical claims."
        let message = ["role": "user", "content": context]
        let body: [String: Any] = switch self {
        case .openAI:
            [
                "model": "gpt-4o-mini",
                "messages": [["role": "system", "content": instructions], message],
                "response_format": [
                    "type": "json_schema",
                    "json_schema": ["name": "exercise", "strict": true, "schema": exerciseOutputSchema],
                ],
            ]
        case .anthropic:
            [
                "model": "claude-haiku-4-5",
                "max_tokens": 1000,
                "system": instructions,
                "messages": [message],
                "output_config": ["format": ["type": "json_schema", "schema": exerciseOutputSchema]],
            ]
        case .gemini:
            [
                "systemInstruction": ["parts": [["text": instructions]]],
                "contents": [["role": "user", "parts": [["text": context]]]],
                "generationConfig": [
                    "responseMimeType": "application/json",
                    "responseJsonSchema": exerciseOutputSchema,
                ],
            ]
        }
        return try JSONSerialization.data(withJSONObject: body)
    }

    private var exerciseOutputSchema: [String: Any] {
        [
            "type": "object",
            "properties": [
                "name": ["type": "string"],
                "primaryMuscle": ["type": "string"],
                "secondaryMuscles": ["type": "array", "items": ["type": "string"]],
                "equipment": ["type": "array", "items": ["type": "string"]],
                "cues": ["type": "array", "items": ["type": "string"]],
                "stimulus": ["type": "string", "enum": TrainingCoverageGroup.allCases.map(\.rawValue)],
                "loadType": ["type": "string", "enum": ["bodyweight", "externalLoad"]],
                "loadEntry": ["type": "string", "enum": ["perSide", "total"]],
                "loadIncrementKg": ["type": "number"],
                "demoCandidates": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "exerciseName": ["type": "string"],
                            "youtubeURL": ["type": "string"],
                            "source": ["type": "string"],
                        ],
                        "required": ["exerciseName", "youtubeURL", "source"],
                        "additionalProperties": false,
                    ],
                ],
            ],
            "required": [
                "name", "primaryMuscle", "secondaryMuscles", "equipment", "cues", "stimulus", "loadType",
                "loadEntry", "loadIncrementKg", "demoCandidates",
            ],
            "additionalProperties": false,
        ]
    }

    func requestBody(context: String) throws -> Data {
        let instructions = "Give a brief supportive coaching suggestion. "
            + "Return JSON with headline, oneNextAction, and explanation. Avoid medical advice."
        let message = ["role": "user", "content": context]
        let body: [String: Any] = switch self {
        case .openAI:
            [
                "model": "gpt-4o-mini",
                "messages": [["role": "system", "content": instructions], message],
                "response_format": ["type": "json_object"],
            ]
        case .anthropic:
            [
                "model": "claude-haiku-4-5",
                "max_tokens": 400,
                "system": instructions,
                "messages": [message],
                "output_config": ["format": ["type": "json_schema", "schema": outputSchema]],
            ]
        case .gemini:
            [
                "systemInstruction": ["parts": [["text": instructions]]],
                "contents": [["role": "user", "parts": [["text": context]]]],
                "generationConfig": [
                    "responseMimeType": "application/json",
                    "responseJsonSchema": outputSchema,
                    "maxOutputTokens": 1024,
                ],
            ]
        }
        return try JSONSerialization.data(withJSONObject: body)
    }

    func responseText(from data: Data) throws -> String {
        let decoder = JSONDecoder()
        let text: String? = switch self {
        case .openAI:
            try decoder.decode(OpenAICompletion.self, from: data).choices.first?.message.content
        case .anthropic:
            try decoder.decode(AnthropicCompletion.self, from: data).content
                .first { $0.type == "text" }?.text
        case .gemini:
            try decoder.decode(GeminiCompletion.self, from: data).candidates?.first?.content?.parts
                .filter { $0.thought != true }.compactMap(\.text).joined()
        }
        guard let text, !text.isEmpty else { throw BYOKCoachError.invalidResponse }
        return text
    }

    private var outputSchema: [String: Any] {
        let fields = ["headline", "oneNextAction", "explanation"]
        return [
            "type": "object",
            "properties": Dictionary(uniqueKeysWithValues: fields.map { ($0, ["type": "string"]) }),
            "required": fields,
            "additionalProperties": false,
        ]
    }
}

private struct OpenAICompletion: Decodable {
    struct ResponseMessage: Decodable { let content: String }
    struct Choice: Decodable { let message: ResponseMessage }
    let choices: [Choice]
}

private struct AnthropicCompletion: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
    }

    let content: [Block]
}

private struct GeminiCompletion: Decodable {
    struct Part: Decodable {
        let text: String?
        let thought: Bool?
    }

    struct Content: Decodable { let parts: [Part] }
    struct Candidate: Decodable { let content: Content? }
    let candidates: [Candidate]?
}
