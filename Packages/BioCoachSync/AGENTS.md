# BioCoachSync package rules

- **Allowed imports:** `Foundation`, `BioCoachDomain`, `HealthKit` (behind `#if canImport(HealthKit)` guards so macOS `swift test` always builds!).
- Never instantiate `HKHealthStore()` in unit tests; expose `HealthDataSourceProtocol` and test against deterministic fakes.
- Deduplication rules in `HealthSnapshotMerger` must preserve higher-fidelity sources (`fitatuViaHealthKit` > `fitatuImport` > `manualEntry` for nutrition) and never double-count workouts or active calories.
- Request every relevant HealthKit read type, behind explicit user consent, and write every Bio-Coach-produced record with a supported HealthKit type back to HealthKit. Maintain source provenance and duplicate-safe writes.
