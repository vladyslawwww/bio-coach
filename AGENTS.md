# Bio-Coach

Bio-Coach is an open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) health and gym control plane for busy, ADHD, and AuDHD brains. It connects strength training (RIR, MMC, tension, Minimum Viable Sessions), NEAT/steps, Fitatu calories/macros via HealthKit, sleep, gym ROI, and mood with deterministic 5-pillar scoring, lagged causality detection, and BYO-Sub AI coaching.

Read [SCOPE.md](SCOPE.md), [GLOSSARY.md](GLOSSARY.md), [docs/trust-pyramid.md](docs/trust-pyramid.md), [docs/testing-guide.md](docs/testing-guide.md), and [docs/design/audhd-ux-and-apple-hig.md](docs/design/audhd-ux-and-apple-hig.md).

## Strict monorepo DAG ([monorepo.json](monorepo.json))

```text
BioCoachDomain (pure Swift 6 value types, Foundation ONLY)
 ├── BioCoachAnalytics   (pure deterministic 5-pillar scoring + causality engine)
 ├── BioCoachSync        (HealthKit/Fitatu/Manual protocols + deduplication)
 ├── BioCoachPersistence (local-first SwiftData+CloudKit repository protocols + test doubles)
 └── BioCoachCoach       (BYOK / Apple Foundation Models / MacBridge + privacy redaction)
      └── Apps/BioCoachIOS, Apps/BioCoachWatch, Apps/BioCoachMacBridge (+ future apps)
```

Read local `AGENTS.md` files before editing a module. Zero circular imports (`./scripts/arch-check.sh`) and zero duplicate helpers/types (`./scripts/symbol-check.sh --list` before writing new code).

## Five ways to hurt yourself (hard bans)

1. **Editing `.xcodeproj` directly.** Edit [project.yml](project.yml), [Package.swift](Package.swift), or [monorepo.json](monorepo.json) and run `./scripts/gen-xcode.sh`.
2. **Breaking layer boundaries, circular imports, or duplicating helpers.** Check `monorepo.json` and `./scripts/symbol-check.sh --list` first.
3. **Touching live user data, insecure transport, or pattern kills.** Never `pkill -f`, never touch live HealthKit in tests, never store secrets in `UserDefaults`, never bypass ATS or security scans (`./scripts/security-scan.sh`).
4. **Lazy shortcuts or non-Apple UI hacks.** No `!`, `try!`, silent `try?`, `print()`, `fatalError()`, `swiftlint:disable:all`, unreasoned disables, bare `TODO` without `(#<issue>)`, `Task.sleep`/`Date()` in tests, or raw `Color(red:)` in `Apps/`. Follow Apple HIG and AuDHD UX rules.
5. **Unsigned commits/PRs, missing issues, stale docs, or Markdown walls.** Every commit and PR must be concise, unslopped, reference its issue (`Refs #N` / `Closes #N`), and sign `Agent-Model:` + `Agent-Harness:`. Publish human-facing specs/prototypes via `publish-brief` (GitHub Pages HTML), never walls of Markdown. Delete or update stale docs (`./scripts/docs-freshness.sh`).

## Model hierarchy, queues, and autonomous delivery

1. **Model routing ([specs/model-hierarchy.json](specs/model-hierarchy.json), [ADR-0007](docs/decisions/ADR-0007-model-hierarchy-and-quota-routing.md)):** Use `./scripts/model-router.sh --role <role>` to maximize free/local/subscription quotas with automatic fallback (exclude high-burn Astra/Carbon; refresh from `artificialanalysis.ai` every 14 days). Never let the same model review itself; reviewers must be higher/equal tier, preferring a different lab. Use `council` for hard cross-lab decisions.
2. **Two queues ([docs/automation-queues.md](docs/automation-queues.md)):** Every new issue enters `queue:triage` (`triage-issue`: ask external reporters in comments, interview owner in chat on outcomes ONLY via `grill-me`) -> promotes to `queue:implementation` (`status:ready`, `AC-1..N`). Ready reviewed PRs merge immediately to `develop`; nightly release cuts `0.1.0+` `experimental` tags, and Release PRs to `main` advance `stable`/`latest` with value-first `CHANGELOG.md`.
3. **ADRs & course corrections:** Record costly-to-reverse owner decisions via `record-adr`. On any owner correction, run `course-correct` to encode a permanent Layer 1/2 guard and log via `./scripts/harness-feedback.sh`.

## Commands (local-to-CI parity)

<important if="you edited any Swift file, doc, HTML brief, script, skill, or config">
Run `./scripts/check.sh --changed` before committing (mirrors CI checks locally). Run `./scripts/check.sh --all` before opening a PR on core packages or scripts.
</important>

- `./scripts/check.sh --changed` | `./scripts/check.sh --all` (full pyramid: security, freshness, briefs, arch, symbols, unslop, format, lint, typecheck, tests, perf, metrics, formal, mutation, xcodegen).
- `./scripts/model-router.sh --role <role>` | `./scripts/publish-brief.sh <file.html>` | `./scripts/symbol-check.sh --list`.
- `./scripts/verify-ios-app.sh` | `./scripts/update-tools.sh [--check|--all]` | `./scripts/harness-feedback.sh [log|audit]`.
