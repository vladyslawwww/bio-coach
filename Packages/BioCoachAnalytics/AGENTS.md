# BioCoachAnalytics package rules

- **Allowed imports:** `Foundation`, `BioCoachDomain`.
- **Forbidden imports:** UI frameworks, `HealthKit`, `SwiftData`, networking, or randomness (`Date()`, `UUID()` inside scoring or correlation algorithms. Always accept explicit inputs so algorithms stay 100% deterministic).
- Every new scoring formula or correlation rule MUST include golden fixture tests in `Tests/BioCoachAnalyticsTests/` covering both positive detection and insufficient-sample / negative cases.
- Never silently divide by zero or return `NaN` / `Infinity`.
