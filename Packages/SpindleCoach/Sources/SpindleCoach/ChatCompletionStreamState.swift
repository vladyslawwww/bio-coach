import Foundation

actor ChatCompletionStreamState {
    struct Block {
        var fields: [String: BYOKJSONValue] = [:]
        var name = ""
        var arguments = ""
    }

    let platform: BYOKPlatform
    var text = ""
    var blocks: [Int: Block] = [:]
    var finished = false
    private var openBlocks: Set<Int> = []
    var stopReason: String?
    private(set) var usage: [String: BYOKJSONValue] = [:]

    init(platform: BYOKPlatform) {
        self.platform = platform
    }

    func receive(_ data: Data) throws -> String? {
        if data == Data("[DONE]".utf8), platform == .openAI {
            finished = true
            return nil
        }
        guard
            let root = try JSONDecoder().decode(BYOKJSONValue.self, from: data).objectValue,
            root["error"] == nil
        else { throw BYOKCoachError.invalidResponse }
        return switch platform {
        case .openAI: readOpenAI(root)
        case .anthropic: try readAnthropic(root)
        case .gemini: nil
        }
    }

    private func readOpenAI(_ root: [String: BYOKJSONValue]) -> String? {
        guard let choice = root["choices"]?.arrayValue?.first?.objectValue else { return nil }
        stopReason = choice["finish_reason"]?.stringValue ?? stopReason
        let delta = choice["delta"]?.objectValue
        for item in delta?["tool_calls"]?.arrayValue ?? [] {
            guard let call = item.objectValue, let index = call["index"]?.intValue else { continue }
            if let id = call["id"] {
                blocks[index, default: Block()].fields["id"] = id
            }
            let function = call["function"]?.objectValue
            blocks[index, default: Block()].name += function?["name"]?.stringValue ?? ""
            blocks[index, default: Block()].arguments += function?["arguments"]?.stringValue ?? ""
        }
        let piece = delta?["content"]?.stringValue ?? delta?["refusal"]?.stringValue
        text += piece ?? ""
        return piece
    }

    private func readAnthropic(_ root: [String: BYOKJSONValue]) throws -> String? {
        let delta = root["delta"]?.objectValue
        mergeUsage(root["message"]?.objectValue?["usage"])
        mergeUsage(root["usage"])
        switch root["type"]?.stringValue {
        case "message_delta":
            stopReason = delta?["stop_reason"]?.stringValue
        case "message_stop":
            guard openBlocks.isEmpty else { throw BYOKCoachError.invalidResponse }
            finished = true
        case "content_block_stop":
            guard let index = root["index"]?.intValue, openBlocks.remove(index) != nil
            else { throw BYOKCoachError.invalidResponse }
        case "content_block_start":
            guard let index = root["index"]?.intValue, let block = root["content_block"]?.objectValue
            else { return nil }
            guard blocks[index] == nil else { throw BYOKCoachError.invalidResponse }
            openBlocks.insert(index)
            blocks[index] = Block(fields: block)
            return block["type"]?.stringValue == "text" ? block["text"]?.stringValue : nil
        case "content_block_delta":
            return try applyAnthropicDelta(delta, index: root["index"]?.intValue)
        default:
            break
        }
        return nil
    }

    /// Counts are running totals, and a later event may leave some out.
    private func mergeUsage(_ update: BYOKJSONValue?) {
        for (name, count) in update?.objectValue ?? [:] where count != .null {
            usage[name] = count
        }
    }

    private func applyAnthropicDelta(_ delta: [String: BYOKJSONValue]?, index: Int?) throws -> String? {
        guard let index, openBlocks.contains(index), let block = blocks[index]
        else { throw BYOKCoachError.invalidResponse }
        if let partial = delta?["partial_json"]?.stringValue {
            blocks[index]?.arguments += partial
        }
        for name in ["text", "thinking", "signature"] {
            guard let piece = delta?[name]?.stringValue else { continue }
            blocks[index]?.fields[name] = .string((block.fields[name]?.stringValue ?? "") + piece)
        }
        return block.fields["type"]?.stringValue == "text" ? delta?["text"]?.stringValue : nil
    }
}
