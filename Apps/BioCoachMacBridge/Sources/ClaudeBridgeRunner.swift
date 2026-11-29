import BioCoachCoach
import Darwin
import Foundation

actor ClaudeBridgeRunner: MacBridgeRunner {
    private let executable: URL
    private var isRunning = false

    init(_ executable: URL) {
        self.executable = executable
    }

    static func installed() -> ClaudeBridgeRunner? {
        let files = FileManager.default
        let candidates = [
            files.homeDirectoryForCurrentUser.appending(path: ".local/bin/claude"),
            URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
            URL(fileURLWithPath: "/usr/local/bin/claude"),
        ]
        return candidates.first { files.isExecutableFile(atPath: $0.path) }.map(Self.init)
    }

    func run(_ scoreBands: MacBridgeScoreBands) async throws -> CoachingBriefResponse {
        guard executable.isFileURL, executable.lastPathComponent == "claude", !isRunning else {
            throw MacBridgeError.unavailable
        }
        isRunning = true
        defer { isRunning = false }
        let payload = try JSONEncoder().encode(scoreBands)
        guard let input = String(bytes: payload, encoding: .utf8) else { throw MacBridgeError.unavailable }
        let destination = executable
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    try Self.execute(at: destination, input: input)
                })
            }
        }
    }

    private static func execute(at executable: URL, input: String) throws -> CoachingBriefResponse {
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        process.environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "PATH": "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin",
            "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
        ]
        process.arguments = arguments(input)
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = output
        try process.run()

        let timeout = DispatchWorkItem { stop(process) }
        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(30), execute: timeout)
        defer {
            stop(process)
            process.waitUntilExit()
            timeout.cancel()
        }
        let data = try readOutput(output.fileHandleForReading)
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw MacBridgeError.unavailable
        }
        return try JSONDecoder().decode(ClaudeOutput.self, from: data).structuredOutput
    }

    private static func stop(_ process: Process) {
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
    }

    private static func readOutput(_ handle: FileHandle) throws -> Data {
        let maxBytes = 32768
        var output = Data()
        while let data = try handle.read(upToCount: maxBytes + 1 - output.count), !data.isEmpty {
            output.append(data)
            guard output.count <= maxBytes else { throw MacBridgeError.unavailable }
        }
        return output
    }

    private static func arguments(_ input: String) -> [String] {
        let instructions = """
        You are a fitness and habit coach. Use only the five categorical scores in the supplied JSON.
        Offer one short, low-effort next action. Avoid medical advice and invented measurements.
        """
        let schema = #"""
        {"type":"object","properties":{"headline":{"type":"string"},"oneNextAction":{"type":"string"},
        "explanation":{"type":"string"}},"required":["headline","oneNextAction","explanation"],
        "additionalProperties":false}
        """#
        return [
            "--safe-mode", "--print", "--tools", "", "--disallowedTools", "*", "--strict-mcp-config",
            "--mcp-config", #"{"mcpServers":{}}"#, "--no-session-persistence",
            "--output-format", "json", "--json-schema", schema, "--system-prompt", instructions, "--", input,
        ]
    }

    private struct ClaudeOutput: Decodable {
        let structuredOutput: CoachingBriefResponse

        enum CodingKeys: String, CodingKey {
            case structuredOutput = "structured_output"
        }
    }
}
