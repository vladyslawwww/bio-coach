# BioCoachSync package rules

- **Allowed imports:** `Foundation`, `BioCoachDomain`, `HealthKit` (behind `#if canImport(HealthKit)` guards so macOS `swift test` always builds!).
- Never instantiate `HKHealthStore()` in unit tests; expose `HealthDataSourceProtocol` and test against deterministic fakes.
- Deduplication rules in `HealthSnapshotMerger` must preserve higher-fidelity sources (`fitatuViaHealthKit` > `fitatuImport` > `manualEntry` for nutrition) and never double-count workouts or active calories.
