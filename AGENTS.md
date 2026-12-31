# Bio-Coach

Bio-Coach is an open-source, local-first, native Apple ecosystem health and gym harness for busy, ADHD, and AuDHD brains. It pairs simple, FitNotes-speed training and health tracking with a BYOK-only AI chat harness that remembers history/progress, reads all data, and modifies everything in the app ([ADR-0012](docs/decisions/ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md)).

Read [SCOPE.md](SCOPE.md), [GLOSSARY.md](GLOSSARY.md), [docs/trust-pyramid.md](docs/trust-pyramid.md), [docs/testing-guide.md](docs/testing-guide.md), and [docs/design/audhd-ux-and-apple-hig.md](docs/design/audhd-ux-and-apple-hig.md).

## Strict monorepo DAG ([monorepo.json](monorepo.json))

```text
BioCoachDomain (pure Swift 6 value types, Foundation ONLY)
 ├── BioCoachAnalytics   (pure deterministic 5-pillar scoring + causality engine)
 ├── BioCoachSync        (HealthKit/Fitatu/Manual protocols + deduplication)
 ├── BioCoachPersistence (on-device SwiftData, repository protocols + test doubles)
 └── BioCoachCoach       (BYOK-only AI chat harness, tool calling, memory + redaction)
      └── Apps/BioCoachIOS, Apps/BioCoachWatch (+ future apps)
```

Read local `AGENTS.md` files before editing a module. Zero circular imports (`./scripts/arch-check.sh`) and zero duplicate helpers/types (`./scripts/symbol-check.sh --list` before writing new code).

## Five ways to hurt yourself (hard bans)

1. **Editing `.xcodeproj` directly.** Edit [project.yml](project.yml), [Package.swift](Package.swift), or [monorepo.json](monorepo.json) and run `./scripts/gen-xcode.sh`.
2. **Breaking layer boundaries, circular imports, or duplicating helpers.** Check `monorepo.json` and `./scripts/symbol-check.sh --list` first.
3. **Touching live user data, insecure transport, or pattern kills.** Never `pkill -f`, never touch live HealthKit in tests, never store secrets in `UserDefaults`, never bypass ATS or security scans (`./scripts/security-scan.sh`).
4. **Lazy shortcuts, non-Apple UI hacks, or bloated UI.** No `!`, `try!`, silent `try?`, `print()`, `fatalError()`, `swiftlint:disable:all`, unreasoned disables, bare `TODO` without `(#<issue>)`, `Task.sleep`/`Date()` in tests, or raw `Color(red:)` in `Apps/`. **Faster-Than-a-Prompt Rule ([ADR-0012](docs/decisions/ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md)):** For actions and configuration, build UI ONLY when doing the action (including cognitive load, learning time, and clicks) is faster than writing a prompt (e.g., logging sets, quick hydration/supplement/biometric sheets); route complex actions to the BYOK AI chat harness with full read/write app control. **Data visualization is exempt:** rich interactive 2D/3D historical data analysis on all tracked metrics is first-class native UI. AI uses provider API keys. Mac Bridge is retired ([ADR-0013](docs/decisions/ADR-0013-retire-mac-bridge.md)).
5. **Unsigned commits/PRs, missing issues, stale docs, or Markdown walls.** Every commit and PR must be concise, unslopped, reference its issue (`Refs #N` / `Closes #N`), and sign `Agent-Model:` + `Agent-Harness:`. Publish human-facing specs/prototypes via `publish-brief` (GitHub Pages HTML), never walls of Markdown. Delete or update stale docs (`./scripts/docs-freshness.sh`).

## Model hierarchy, queues, and autonomous delivery

1. **Model routing ([specs/model-hierarchy.json](specs/model-hierarchy.json), [ADR-0007](docs/decisions/ADR-0007-model-hierarchy-and-quota-routing.md)):** Use `./scripts/model-router.sh --role <role>` to maximize free/local/subscription quotas with fallback (exclude Astra/Carbon; 14-day `artificialanalysis.ai` refresh). No self-review (fallback: ADR-0006); prefer cross-lab reviewers and `council` for hard trade-offs.
2. **PO-to-slices & zero-human review ([ADR-0006](docs/decisions/ADR-0006-zero-human-code-review-autonomous-pipeline.md), [docs/automation-queues.md](docs/automation-queues.md)):** Interview owner on outcomes ONLY (`grill-me`), triage `queue:triage` -> `queue:implementation` (`status:ready`, `AC-1..N`), build slices on `feat/issue-<N>-<slug>` with cross-lab `review-slice` + `uat-feature` ([specs/feature-map.json](specs/feature-map.json)) before merging to `develop` (nightly `experimental` tags; Release PRs to `main` advance `stable`/`latest`).
3. **ADRs & course corrections:** Record costly-to-reverse decisions via `record-adr`. On any owner correction, run `course-correct` to encode a Layer 1/2 guard and log via `./scripts/harness-feedback.sh`.
4. **Owner delegation.** A state-of-the-art agent may take in-scope actions on the owner's behalf without asking again when they incur no cost to the owner and carry no risk of irreversible loss of important private data. Follow applicable safety and access requirements. If an action needs owner input, continue independent work while waiting. For iOS, run tests and unsigned builds while signing or pairing is pending.
   - When explicitly asked to continue until merged, the active agent owns delivery through merge. After delegated work or reviews, address findings, rerun checks, and continue in the existing worktree even if a delegate fails or exhausts quota. Hand off early only for a concrete blocker requiring owner input or access.

## Commands (local-to-CI parity)

<important if="you edited any Swift file, doc, HTML brief, script, skill, or config">
Run `./scripts/check.sh --changed` before committing (mirrors CI checks locally). Run `./scripts/check.sh --all` before opening a PR on core packages or scripts.
</important>

- `./scripts/check.sh --changed` | `./scripts/check.sh --all` (full pyramid: security, freshness, briefs, arch, symbols, unslop, format, lint, typecheck, tests, perf, metrics, formal, mutation, xcodegen).
- `./scripts/model-router.sh --role <role>` | `./scripts/publish-brief.sh <file.html>` | `./scripts/symbol-check.sh --list`.
- `./scripts/verify-ios-app.sh` | `./scripts/update-tools.sh [--check|--all]` | `./scripts/harness-feedback.sh [log|audit]`.
