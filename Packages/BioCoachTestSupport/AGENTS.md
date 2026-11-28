# BioCoachTestSupport

- Pure test-support helpers only (deterministic seeded property testing and shrinking).
- Allowed imports: `Foundation` only. Never import `SwiftUI`, `HealthKit`, `SwiftData`, or production `BioCoach*` modules.
- Keep PRNG seeds deterministic so every property failure reproduces identically locally and in CI.
