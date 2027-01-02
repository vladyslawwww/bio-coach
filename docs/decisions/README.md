# Architecture Decision Records (ADRs)

ADRs explain why something was built the way it was. Most were written by agents. They are context, not rules: when a better option or a new need appears, override one immediately, without human approval, and update it in the same PR. If a new ADR replaces it, delete the old file and its row: git history keeps the past, and this folder holds only what is true now.

An ADR is never a reason to refuse or delay a request. Safety, privacy, and secret-handling rules live in `AGENTS.md` and the check scripts, and still apply.

## When to write an ADR (reasonable bar)
Write a concise ADR (under 45 lines) when a decision:
- Adds or changes a module, layer boundary, or dependency in `monorepo.json`.
- Changes persistence, sync, HealthKit/Fitatu integration, privacy, or AI architecture.
- Introduces a third-party SwiftPM dependency or changes the GitOps / release workflow.
- Captures an owner decision whose reason would otherwise be lost.

## When NOT to write an ADR
Skip ADRs for routine vertical slices, UI polish, bug fixes, test additions, or formatting changes.

## Index

| ADR | Decision | Status |
| --- | --- | --- |
| [ADR-0001](ADR-0001-native-swift-swiftpm-xcodegen.md) | Native Swift 6, SwiftUI, SwiftPM packages, and XcodeGen | Accepted |
| [ADR-0003](ADR-0003-healthkit-fitatu-sync.md) | Food is logged in Spindle; HealthKit brings everything else | Accepted |
| [ADR-0005](ADR-0005-gitops-branching-and-release-cycle.md) | Two-branch GitOps (`main` stable, `develop` experimental) and PR-gated releases | Accepted |
| [ADR-0006](ADR-0006-zero-human-code-review-autonomous-pipeline.md) | Zero-human-code-review autonomous delivery and adversarial cross-model verification | Accepted |
| [ADR-0007](ADR-0007-model-hierarchy-and-quota-routing.md) | Tiered model hierarchy, quota-aware routing, and automated fallback | Accepted |
| [ADR-0008](ADR-0008-on-device-health-storage.md) | On-device health storage | Accepted |
| [ADR-0009](ADR-0009-science-hypertrophy-engine.md) | Clean-room science-based hypertrophy engine and mesocycle autoregulation | Accepted |
| [ADR-0011](ADR-0011-automated-semver-and-stable-promotion.md) | Automated Semantic Versioning and stable `main` promotion | Accepted |
| [ADR-0012](ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md) | Faster-Than-a-Prompt UI philosophy and BYOK-only AI harness | Accepted |
| [ADR-0014](ADR-0014-anatomy-deep-dive-and-sourced-comparisons.md) | Selectable 3D anatomy and sourced population comparisons | Accepted |
| [ADR-0015](ADR-0015-openui-components-in-clew-chat.md) | Native components in Clew replies through OpenUI | Accepted |
| [ADR-0016](ADR-0016-on-device-voice-input.md) | On-device voice input with Apple Speech and optional TinyASR packs | Accepted |
| [ADR-0018](ADR-0018-five-pillars-you-can-act-on.md) | Food, Movement, Strength, Mind and Sleep, with one scoring rule | Accepted |
| [ADR-0019](ADR-0019-goals-that-follow-a-result.md) | One wanted result with fixed limits, and a goal for each pillar | Accepted |
| [ADR-0020](ADR-0020-the-day-in-the-colours-of-the-sky.md) | One next step, with a scene and the colours of the time of day on every device | Accepted |
| [ADR-0021](ADR-0021-suggestions-from-goals-and-habits.md) | Offers from goals and four weeks of use, which change nothing without a yes | Accepted |
| [ADR-0022](ADR-0022-milestones-that-move-with-your-pace.md) | Pace-adjusted milestones replacing streaks across analytics, iPhone, and Clew | Accepted |
| [ADR-0023](ADR-0023-personal-recaps-from-real-evidence.md) | Evidence-backed week, month, quarter, year, and milestone recaps with no fixed length | Accepted |
| [ADR-0017](ADR-0017-spindle-brand-and-one-path-navigation.md) | Spindle brand, shared tokens and navigation without a tab bar | Accepted |
