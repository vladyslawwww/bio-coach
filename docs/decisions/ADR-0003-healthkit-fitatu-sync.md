# ADR-0003: HealthKit + Fitatu Synchronization & Deduplication

- **Status:** Accepted
- **Date:** 2026-11-28

## Context
Fitatu is the primary nutrition/macro tracker used by the author, and Fitatu does not offer an official public REST API. However, Fitatu natively supports two-way synchronization with Apple Health (HealthKit), writing dietary energy, protein, carbohydrates, and fats directly to HealthKit.

## Decision
1. Use **Apple HealthKit** as the primary ingestion bus for Fitatu nutrition data, Apple Watch workouts, steps/NEAT, sleep, resting HR, and HRV.
2. Support CSV/manual fallback imports via `DataSourceKind.fitatuImport` and `.manualEntry`.
3. Enforce deterministic per-day deduplication in `HealthSnapshotMerger` so workouts and active calories are never double-counted when Fitatu, Apple Watch, and iPhone all write to HealthKit.

## Consequences
- Reliable, ToS-compliant Fitatu integration on iOS with zero fragile web scraping.
- Onboarding UI must include a 3-step guide to enable Fitatu -> Apple Health permissions.
