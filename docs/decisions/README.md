# Architecture Decision Records (ADRs)

ADRs explain why something was built the way it was. Most were written by agents. They are context, not rules: when a better option or a new need appears, override one immediately, without human approval, and update or supersede it in the same PR.

An ADR is never a reason to refuse or delay a request. Safety, privacy, and secret-handling rules live in `AGENTS.md` and the check scripts, and still apply.

## When to write an ADR (reasonable bar)
Write a concise ADR (under 45 lines) when a decision:
- Adds or changes a module, layer boundary, or dependency in `monorepo.json`.
- Changes persistence, sync, HealthKit/Fitatu integration, privacy, or BYO-Sub AI architecture.
- Introduces a third-party SwiftPM dependency or changes the GitOps / release workflow.
- Captures an owner decision whose reason would otherwise be lost.

## When NOT to write an ADR
Skip ADRs for routine vertical slices, UI polish, bug fixes, test additions, or formatting changes.

## Index

| ADR | Decision | Status |
| --- | --- | --- |
| [ADR-0001](ADR-0001-native-swift-swiftpm-xcodegen.md) | Native Swift 6, SwiftUI, SwiftPM packages, and XcodeGen | Accepted |
| [ADR-0002](ADR-0002-local-first-swiftdata-cloudkit.md) | Local-first persistence with SwiftData and private CloudKit | Superseded |
| [ADR-0003](ADR-0003-healthkit-fitatu-sync.md) | HealthKit + Fitatu two-way sync and deterministic deduplication | Accepted |
| [ADR-0004](ADR-0004-byo-sub-ai-architecture.md) | BYO-Subscription and BYOK AI coaching architecture | Superseded by ADR-0012 |
| [ADR-0005](ADR-0005-gitops-branching-and-release-cycle.md) | Two-branch GitOps (`main` stable, `develop` experimental) and PR-gated releases | Accepted |
| [ADR-0006](ADR-0006-zero-human-code-review-autonomous-pipeline.md) | Zero-human-code-review autonomous delivery and adversarial cross-model verification | Accepted |
| [ADR-0007](ADR-0007-model-hierarchy-and-quota-routing.md) | Tiered model hierarchy, quota-aware routing, and automated fallback | Accepted |
| [ADR-0008](ADR-0008-on-device-health-storage.md) | On-device health storage | Accepted |
| [ADR-0009](ADR-0009-science-hypertrophy-engine.md) | Clean-room science-based hypertrophy engine and mesocycle autoregulation | Accepted |
| [ADR-0010](ADR-0010-calm-kinetic-editorial-design-system.md) | Calm Kinetic Editorial design system and Layer 1 UI guards | Superseded by ADR-0017 |
| [ADR-0011](ADR-0011-automated-semver-and-stable-promotion.md) | Automated Semantic Versioning and stable `main` promotion | Accepted |
| [ADR-0012](ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md) | Faster-Than-a-Prompt UI philosophy and BYOK-only AI harness | Accepted |
| [ADR-0013](ADR-0013-retire-mac-bridge.md) | Retire the Mac Bridge app and release artifact | Accepted |
| [ADR-0014](ADR-0014-anatomy-deep-dive-and-sourced-comparisons.md) | Selectable 3D anatomy and sourced population comparisons | Accepted |
| [ADR-0015](ADR-0015-openui-components-in-coach-chat.md) | Native components in Coach replies through OpenUI | Accepted |
| [ADR-0016](ADR-0016-on-device-voice-input.md) | On-device voice input with Apple Speech and optional TinyASR packs | Accepted |
| [ADR-0017](ADR-0017-spindle-brand-and-one-path-navigation.md) | Spindle brand, shared tokens and navigation without a tab bar | Accepted |
