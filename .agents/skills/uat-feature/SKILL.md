---
name: uat-feature
description: Independent multi-level feature UAT reviewer. Runs after all slices merge into feat/issue-<N>-<slug>, ignores implementer claims, sweeps every state/flow/action sequence in specs/feature-map.json on the real iOS app, and approves merge into develop.
---

# UAT feature (independent multi-level verification and real-app sweep)

Run after ALL child slices have merged into the feature integration branch `feat/issue-<N>-<slug>` and before merging into `develop` ([ADR-0006](../../../docs/decisions/ADR-0006-zero-human-code-review-autonomous-pipeline.md)).

## Non-negotiable rules

1. **Independent cross-model reviewer:** Must run on a different model family from the feature implementers, unless the ADR-0006 same-provider fallback applies.
2. **Zero trust:** Ignore implementer summaries and PR checkboxes. Prove every Feature Acceptance Criterion (`FAC-1`, `FAC-2`, ...) directly from the integrated build.

## Multi-level verification procedure

1. **Level 1 & 2 (Full deterministic pyramid):**
   Run `./scripts/check.sh --all` on `feat/issue-<N>-<slug>` (verifies Swift 6 strict typecheck, lint, format, monorepo DAG/cycles, symbol uniqueness, unslop, unit/property/integration/regression tests, perf budgets, code metrics, TLA+/BFS formal verification, mutation testing, feature-map drift, and XcodeGen).
2. **Level 3 (Feature Map state & transition planner):**
   Run `./scripts/verify-feature-map.sh` and read `.build/reports/feature-map-checklist.md` plus every affected file under `.agents/skills/verify-app/references/features/`.
3. **Level 4 (Live iOS Simulator UAT & action-sequence sweep):**
   - Run `./scripts/verify-ios-app.sh doctor`.
   - Run `./scripts/verify-ios-app.sh --sweep-scenarios --out-dir .agents/artifacts/uat-<N>` to launch and screenshot every directly launchable scenario (`empty`, `populated`, `offline`, `error`, plus feature-specific launch scenarios).
   - Drive EVERY multi-step action sequence listed in `.build/reports/feature-map-checklist.md` on the running simulator (via T3 Code `device_open` + `agent-device` or XCUITest), capturing screenshots for derived post-action states (`*CheckedIn`, undo/reverse states, error retry recovery) and explicitly proving:
     - Every primary user flow and ADHD <=2-tap constraint
     - Every reverse state (undo, edit, delete, error retry)
     - Offline mode without AI key
     - Reload/relaunch persistence where applicable
     - Sensory Safe Mode and Reduce Motion exercised independently across all affected surfaces, including root flows outside `ContentView` (such as `IntakeGateView`): verify spring suppression with live observation or screen recording for each setting independently, and verify Sensory Safe Mode haptic gating with an instrumented assertion or physical-device observation
   - Inspect every captured screenshot directly (never accept "look, it opens" captures) against the **Visual design review gate** ([ADR-0010](../../../docs/decisions/ADR-0010-calm-kinetic-editorial-design-system.md)):
     - Spindle primitives and `SpindleTokens.xcassets` colours ([guide](../../../docs/design/spindle.md)) (no cluttered text-dense gray card dumps or ad-hoc card stacks outside `DesignSystem/`).
     - Light, Dark, and High Contrast legibility across primary CTAs, badges, and pillar accents.
     - Progressive disclosure keeping default screens uncluttered and core actions within <=2 taps.
4. **Verdict:**
   - Any defect in any level (including visual hierarchy, contrast, progressive disclosure, or Sensory Safe Mode failures) -> post exact reproduction steps, screenshot path, and failing `FAC-N`, reject the Feature PR, and return to implementer.
   - All levels verified with concrete evidence -> approve the Feature PR (`feat/issue-<N>-<slug>` -> `develop`) with your model family, command outputs, and screenshot proof paths.
