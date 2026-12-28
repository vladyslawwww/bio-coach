# Apps/BioCoachIOS surface rules

- **Faster-Than-a-Prompt Rule (ADR-0012):** Build native UI ONLY for actions faster than writing a prompt (counting cognitive load, time to understand, and clicks), such as logging training sets, rest timer, exercise charts, and 1-tap check-ins. Route complex planning, configuration, and reviews to the BYOK AI chat harness.
- **BYOK-Only Harness:** Never add Apple Foundation Models, MacBridge, or local LLM paths to iOS. Every user-editable capability must also be exposed to the BYOK AI harness tools.
- Keep Views thin: zero scoring math, correlation logic, or HealthKit queries directly in SwiftUI Views. Delegate to packages.
- Support Dynamic Type, Dark Mode, offline training without a key, and reversible undo/delete on every logged item.
- Never edit `BioCoach.xcodeproj`; edit `project.yml` and run `./scripts/gen-xcode.sh`.
