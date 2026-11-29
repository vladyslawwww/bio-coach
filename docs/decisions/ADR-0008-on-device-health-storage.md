# ADR-0008: On-device health storage

- **Status:** Accepted, supersedes [ADR-0002](ADR-0002-local-first-swiftdata-cloudkit.md)
- **Date:** 2026-11-29
- **Decided by:** Bio-Coach owner

## Context

The original plan called for private CloudKit sync of health snapshots and workouts. Apple's App Review Guidelines §5.1.3(ii) prohibit apps from storing personal health information in iCloud. [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/#health-and-health-research)

## Decision

1. Keep health snapshots, manual check-ins, imported nutrition, and gym records on the device. Configure the SwiftData health store with `cloudKitDatabase: .none` and keep its original per-app location.
2. Preserve offline create, edit, delete, and undo behavior across the local repositories.
3. Exchange completed workouts directly between paired Watch and iPhone through WatchConnectivity. HealthKit remains the system source for permitted imports.

## Consequences

The app's health history is specific to the device holding the records. A private CloudKit container would still store personal health information in iCloud, so it is unsuitable for Bio-Coach health stores.
