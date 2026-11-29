# ADR-0002: Local-First Persistence with SwiftData & Private CloudKit

- **Status:** Superseded by [ADR-0008](ADR-0008-on-device-health-storage.md)
- **Date:** 2026-11-28

## Context
Health, mood, sleep, and gym performance data are deeply personal. Hosting a third-party cloud database adds operational cost, account friction (hostile to ADHD onboarding), and privacy risk for an open-source project.

## Decision
1. Store all user data locally on device via `SwiftData` behind `HealthSnapshotRepositoryProtocol`.
2. Sync seamlessly across the user's own iPhone, Apple Watch, and Mac via Apple's private **CloudKit** container.
3. Provide `InMemoryHealthSnapshotRepository` for fast, deterministic unit tests.

## Consequences
- Zero server hosting cost and 100% offline functionality.
- Every persistence model must support reversible edits and deletion.
