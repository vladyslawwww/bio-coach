# ADR-0006: Zero-human-code-review autonomous delivery and adversarial cross-model verification

- **Status:** Accepted
- **Date:** 2026-11-28
- **Decided by:** Project owner

## Context
The project owner acts strictly as Product Owner (defining user outcomes, ADHD behavior, and outcome trade-offs). No human developer will manually review code or PR diffs. All implementation, code review, integration, and User Acceptance Testing (UAT) must be executed reliably by coding agents.

## Decision
1. **Product-Owner-only interviews:** During discovery (`grill-me`), agents interview the owner ONLY on desired user outcomes, observable behavior, and genuine outcome trade-offs. Agents never ask the owner implementation questions; they pick the strongest technical design using `SCOPE.md`, `GLOSSARY.md`, `monorepo.json`, and existing ADRs.
2. **Feature integration branches and vertical slices:** Large features get a Feature Spec (`type:spec` with `FAC-1..N`) and a Feature Integration Branch (`feat/issue-<N>-<slug>` branched from `develop`). Child slices (`slice/issue-<M>-<slug>`) target `feat/issue-<N>-<slug>`.
3. **Zero-trust cross-model adversarial slice review:** Every slice PR is reviewed by an independent agent on a **different model family** (`review-slice`). Reviewers never trust implementer PR summaries, claims, or docs; they inspect only code, tests, diffs, and independent `./scripts/check.sh --all` execution.
4. **Independent multi-level feature UAT:** After all slices merge into `feat/issue-<N>-<slug>`, a separate cross-model UAT agent (`uat-feature`) verifies the entire integrated feature across deterministic gates, the behavior-level Feature Map (`specs/feature-map.json`), and live Simulator clicks/screenshots across every state, flow, and action sequence before merging into `develop`.

## Alternatives rejected
- **Self-review by the same model or trusting PR descriptions:** Same-model review shares blind spots and accepts plausible-sounding claims without proof.
- **Merging slices directly to `develop` without feature-level UAT:** Breaks integrated user flows when cross-slice state transitions interact.

## Consequences
- Every UI screen and interactive control must declare stable `AccessibilityID`s, DEBUG launch scenarios (`AppLaunchScenario`), and Feature Map entries (`specs/feature-map.json`), enforced mechanically by `./scripts/verify-feature-map.sh`.
- All review verdicts and UAT evidence are recorded on GitHub PRs and issues.
