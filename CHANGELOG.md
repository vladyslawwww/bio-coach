# Changelog

All notable changes to Bio-Coach are documented in this file.
Format follows Keep a Changelog and Semantic Versioning.

## [Unreleased]

### Added
- Native Swift 6 + SwiftUI monorepo (`Packages/` + `Apps/`), `monorepo.json` DAG, and XcodeGen `project.yml`.
- Five motivating pillar scores (`Physique`, `Longevity`, `Strength`, `Consistency`, `Readiness`), Gym Membership ROI, and lagged causality detection (`CausalityCorrelationEngine`).
- Full Agent Trust Pyramid: SwiftFormat, SwiftLint strict, Swift 6 strict concurrency typecheck, unit/property/integration/regression tests, mutation testing, TLA+/BFS formal verification, scientific code metrics, performance latency budgets, symbol uniqueness check, and unslop linting.
- Cross-harness support for OpenCode, Codex, Antigravity, Claude Code, and T3 Code.
- Two-branch GitOps workflow (`main` stable, `develop` experimental) with PR-gated CI and tagged releases.
