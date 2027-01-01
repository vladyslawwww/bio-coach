# Apps/SpindleIOS surface rules

- **Screens:** follow skill `spindle-design-patterns`; use `swift-charts` for charts. Repo bans override skill samples.
- **Faster-Than-a-Prompt (ADR-0012):** Build action/config UI only when faster than prompting, including cognitive load and clicks (e.g. set logging, rest timer, quick check-ins). Route complex planning/config/reviews to BYOK Coach. Data viz is exempt: use interactive Charts and SceneKit for history.
- **Muscle anatomy:** A 3D muscle deep dive requires selectable anatomy linked to workout data; charts/filters are not substitutes. Goal shapes are illustrative. Percentiles need sourced compatible cohorts and must be omitted when evidence is weak.
- **BYOK chat:** Coach chat uses BYOK providers. Voice input is on-device (`SpindleVoice`). Expose every editable capability as a Coach tool.
- Keep Views thin: zero scoring math, correlation logic, or HealthKit queries directly in SwiftUI Views. Delegate to packages.
- Support Dynamic Type, Dark Mode, offline training without a key, and reversible undo/delete on every logged item.
- Never edit `Spindle.xcodeproj`; edit `project.yml` and run `./scripts/gen-xcode.sh`.
