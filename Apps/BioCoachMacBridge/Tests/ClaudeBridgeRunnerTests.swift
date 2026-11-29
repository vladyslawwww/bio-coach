import BioCoachCoach
import Foundation
import Testing

// WHITEBOX: Inject a local fixture executable at the process boundary.
@testable import BioCoachMacBridge

struct ClaudeBridgeRunnerTests {
    @Test("AC-2 a local Claude fixture receives only structured bands and returns its parsed brief")
    func structuredOutput() async throws {
        let script = #"""
        #!/bin/sh
        test /dev/fd/2 -ef /dev/null || exit 41
        test -z "${ANTHROPIC_API_KEY:-}" || exit 42
        for arg do
            input="$arg"
        done
        case "$input" in
            *injected*|*aaaa*) exit 43 ;;
        esac
        bands="$(printf '%s' "$input" | /usr/bin/plutil -extract readiness raw -o - -)" || exit 44
        test "$bands" = low || exit 45
        printf '%s\n' 'private CLI diagnostic' >&2
        printf '%s\n' '{"result":"private CLI diagnostic","structured_output":' \
          '{"headline":"Today","oneNextAction":"Take a walk","explanation":"Start small"}}'
        """#
        let response = try await run(script)
        #expect(response.statusCode == 200)
        let body = try JSONDecoder().decode([String: String].self, from: response.body)
        #expect(body == ["headline": "Today", "oneNextAction": "Take a walk", "explanation": "Start small"])
    }

    @Test(
        "AC-3 unapproved tools, non-zero exit and malformed stdout fail without echoing output",
        arguments: CLIFailure.allCases
    )
    func cliFailure(fixture: CLIFailure) async throws {
        let validOutput = #"""
        {"structured_output":{"headline":"Today","oneNextAction":"Walk","explanation":"Start small"}}
        """#
        let output = fixture == .malformedOutput ? "private diagnostic" : validOutput
        let tool = fixture == .unapprovedTool ? "other-tool" : "claude"
        let exit = fixture == .nonZeroExit ? 5 : 0
        let response = try await run("#!/bin/sh\nprintf '%s' '\(output)'\nexit \(exit)\n", tool: tool)
        #expect(response.statusCode == 503)
        #expect(response.body.isEmpty)
    }

    enum CLIFailure: CaseIterable {
        case unapprovedTool, nonZeroExit, malformedOutput
    }

    private func run(
        _ script: String,
        tool: String = "claude"
    ) async throws -> (body: Data, statusCode: Int) {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer {
            do { try files.removeItem(at: directory) } catch { Issue.record("Could not remove test fixture") }
        }
        let executable = directory.appending(path: tool)
        try Data(script.utf8).write(to: executable)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)

        let token = String(repeating: "a", count: 64)
        let service = MacBridgeService(
            secrets: FixedBridgeToken(value: token),
            runner: ClaudeBridgeRunner(executable)
        )
        let body = #"""
        {"physique":"medium","longevity":"high","strength":"low","consistency":"high","readiness":"low",
        "note":"injected private note","token":"injected"}
        """#
        return await service.respond(path: "/coach", authorization: "Bearer \(token)", body: Data(body.utf8))
    }
}

private struct FixedBridgeToken: SecretStoreProtocol {
    let value: String

    func readSecret(forKey key: String) -> String? {
        value
    }

    func saveSecret(_ value: String, forKey key: String) {}
    func deleteSecret(forKey key: String) {}
}
