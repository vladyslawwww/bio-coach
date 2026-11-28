---
name: verify-app
description: Build, boot, and interactively click through BioCoachIOS in the iOS Simulator across T3 Code, OpenCode, Codex, Antigravity, and Claude Code to prove UI flows work at runtime.
---

# Verify app at runtime

Unit tests prove pure logic. UI changes require runtime verification where you launch the app, interact with real controls, and inspect screenshots.

## Procedure

1. **Add stable accessibility identifiers:** Every interactive SwiftUI button, input, and key metric must declare `.accessibilityIdentifier("biocoach.<screen>.<element>")` so agents across harnesses can tap elements deterministically.
2. **In T3 Code (preferred when `device_*` MCP tools exist):**
   - Call `device_list` to find an iOS Simulator, then `device_open` to boot it and receive the pinned `agent-device` CLI invocation.
   - Build and install `BioCoachIOS` via `./scripts/verify-ios-app.sh`.
   - Drive real taps and text input with `agent-device` against accessibility identifiers, and capture proof via `device_screenshot`.
3. **In OpenCode, Codex, Antigravity, or Claude Code (CLI flow):**
   - Run `./scripts/verify-ios-app.sh --out-dir .agents/artifacts/issue-<N>/screenshots`.
   - Run targeted XCUITest suites when interaction flows exist, or inspect captured screenshots directly with `read_file`.
4. **Never claim visual verification without evidence.** Attach or cite the exact screenshot path and interaction steps executed. If Xcode's license is not yet accepted on the host, report the exact `verify-ios-app.sh` exit-2 diagnostic instead of faking verification.
