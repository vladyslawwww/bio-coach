# SpindleDomain package rules

- **Allowed imports:** `Foundation` ONLY.
- **Forbidden imports:** `SwiftUI`, `UIKit`, `WatchKit`, `HealthKit`, `SwiftData`, `CloudKit`, `Combine`, `URLSession`, or any other `Spindle*` module.
- All public types must be immutable value types (`struct` or `enum`), `Equatable`, `Codable`, and `Sendable`.
- Enforce invariants in throwing `init` methods using typed `DomainValidationError` cases.
- Use exact names from [../../GLOSSARY.md](../../GLOSSARY.md).
