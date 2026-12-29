# Apps/BioCoachIOS surface rules

- **Faster-Than-a-Prompt Rule (ADR-0012):** For actions and configuration, build native UI ONLY when faster than writing a prompt (counting cognitive load, time to understand, and clicks), such as logging training sets, rest timer, 1-tap check-ins, and focused hydration/supplement/biometric drill-down sheets. Route complex planning, configuration, and reviews to the BYOK AI chat harness. **Data visualization is exempt from the action rule:** deep interactive 2D (`Charts`) and 3D (`SceneKit`) historical analytics across all domains are first-class native UI.
- **BYOK-Only Harness:** Never add Apple Foundation Models, MacBridge, or local LLM paths to iOS. Every user-editable capability must also be exposed to the BYOK AI harness tools.
- Keep Views thin: zero scoring math, correlation logic, or HealthKit queries directly in SwiftUI Views. Delegate to packages.
- Support Dynamic Type, Dark Mode, offline training without a key, and reversible undo/delete on every logged item.
- Never edit `BioCoach.xcodeproj`; edit `project.yml` and run `./scripts/gen-xcode.sh`.
