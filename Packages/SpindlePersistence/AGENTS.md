# SpindlePersistence package rules

- **Allowed imports:** `Foundation`, `SpindleDomain`, `SQLite3` (backup copies only), `SwiftData` (behind `#if canImport(SwiftData)` where needed).
- Every repository method must be `Sendable`-safe and testable via `InMemoryHealthSnapshotRepository`.
- Every create/upsert operation MUST have a corresponding update and delete (reverse state) operation covered by unit tests.
