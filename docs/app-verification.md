# Runtime app verification guide (clicking and using BioCoachIOS)

Pure SwiftPM packages prove domain, analytics, sync, privacy, and persistence logic in milliseconds. Any UI or platform change in `Apps/BioCoachIOS` or `Apps/BioCoachWatch` must also be verified by running and interacting with the real app on the iOS Simulator.

## One-time host setup (macOS)

```bash
sudo xcode-select -s /Applications/Xcode.app
sudo xcodebuild -license accept
xcodebuild -runFirstLaunch
```

## Verification paths by harness

1. **T3 Code (`device_*` + `agent-device`):**
   - Call `device_list` and `device_open` to boot an iOS Simulator in the Device panel.
   - Run `./scripts/verify-ios-app.sh` to build, install, and launch `BioCoachIOS`.
   - Use the pinned `agent-device` CLI returned by `device_open` to tap controls by `.accessibilityIdentifier` (defined in `AccessibilityID`) and inspect screen state with `device_screenshot`.
2. **OpenCode, Codex, Antigravity, Claude Code (CLI):**
   - Run `./scripts/verify-ios-app.sh --out-dir .agents/artifacts/issue-<N>/screenshots`.
   - Inspect screenshots directly and run XCUITest targets for multi-step user journeys.

## Accessibility identifier convention

Name every interactive control `biocoach.<screen>.<control>` (for example, `biocoach.root.quickLogButton`) so runtime verification scripts and `agent-device` clicks stay resilient across layout changes.
