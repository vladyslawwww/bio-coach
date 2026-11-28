# Apps/BioCoachIOS surface rules

- Keep Views thin: zero scoring math, correlation logic, or HealthKit queries directly in SwiftUI Views. Delegate to packages.
- **ADHD UX Mandate:** Core actions (log set with RIR/MMC/tension, 1-tap mood check-in, start Minimum Viable Session) must be <= 2 taps with zero shame-based copy.
- Support Dynamic Type, Dark Mode, offline mode, and reversible undo/delete on every logged item.
- Never edit `BioCoach.xcodeproj`; edit `project.yml` and run `./scripts/gen-xcode.sh`.
