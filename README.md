<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-light.svg">
  <img alt="Spindle" src="docs/assets/hero-dark.svg" width="100%">
</picture>

<br />

**One turn at a time.** Spindle is a native iPhone and Apple Watch app for training, food, sleep and recovery. It shows the day and one next step.
Built local-first in Swift 6 for busy, ADHD and AuDHD brains. The repository and its modules keep the working name Bio-Coach.

<br />

[![Release](https://img.shields.io/github/v/release/vladyslawwww/bio-coach?style=flat-square&color=10B981&label=stable)](https://github.com/vladyslawwww/bio-coach/releases/latest)
[![Experimental](https://img.shields.io/github/v/release/vladyslawwww/bio-coach?include_prereleases&filter=*-exp.*&style=flat-square&color=3B82F6&label=experimental)](https://github.com/vladyslawwww/bio-coach/releases?q=exp&expanded=true)
[![CI](https://img.shields.io/github/actions/workflow/status/vladyslawwww/bio-coach/ci.yml?branch=develop&style=flat-square&label=CI)](https://github.com/vladyslawwww/bio-coach/actions/workflows/ci.yml)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)](Package.swift)
[![Platforms](https://img.shields.io/badge/Apple-iOS%2018%20%7C%20watchOS%2011%20%7C%20macOS%2015-0A84FF?style=flat-square)](project.yml)
[![Zero 3rd-Party Deps](https://img.shields.io/badge/SwiftPM%203rd--Party%20Deps-0-38BDF8?style=flat-square)](specs/license-policy.json)
[![License: MIT](https://img.shields.io/badge/License-MIT-A78BFA?style=flat-square)](LICENSE)

<p>
  <a href="#features">Features</a> &middot;
  <a href="#five-motivating-pillars">Five Pillars</a> &middot;
  <a href="#download">Download</a> &middot;
  <a href="#architecture">Architecture</a> &middot;
  <a href="#build-and-verify">Build &amp; Verify</a> &middot;
  <a href="#bring-your-own-ai-agent">BYO Agent</a> &middot;
  <a href="#documentation">Docs</a>
</p>

</div>

---

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Science-based offline hypertrophy</h3>
      Build 4-to-8-week mesocycles with RIR wave progression and deloads, track weekly direct and fractional sets against MV-to-MRV landmarks, pick from a 50+ movement SFR catalog, log drop/rest-pause/myo-rep sets, compute barbell plates and warm-up ramps offline, and adapt volume from post-session biofeedback.
    </td>
    <td width="50%" valign="top">
      <h3>One path, one next step</h3>
      Open the app to a sentence, a button and five labelled threads, one per pillar. Everything else is a tap or a search away. Log a set in two taps, take a 15-minute session on a low day, and turn on Calm mode to stop motion and haptics. No streaks and no blame. See the <a href="docs/design/spindle.md">design guide</a>.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Apple Health, Fitatu &amp; Calendar sync</h3>
      Read workouts, sleep, steps, HRV, and nutrition from HealthKit, import Fitatu CSV exports with atomic day-level replacement and undo, log manual daily check-ins, and schedule gym or walk blocks around your calendars with owned event export and +30m or 15-min MVS fallback.
    </td>
    <td width="50%" valign="top">
      <h3>BYOK AI chat harness with app tool calling</h3>
      Training and health logs work offline. Days logged counts what you did and never resets. With an OpenAI, Anthropic or Gemini key in Keychain, Coach can compare your logs, calculate changes, save routines with exercise cues and schedule sessions. Approve individual searches of Europe PMC or Wikipedia and YouTube metadata checks before attaching media links.
      <br><br>
      Ask for a check-in to schedule one local reminder. Enable proactive check-ins for a read-only review using your API key when you next open Coach after the reminder.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Apple Watch, Widgets &amp; Live Activities</h3>
      Log sets on Apple Watch with durable offline transfer to iPhone, run an in-workout rest timer with Lock Screen Live Activity updates, and launch today's check-in or training straight from Home and Lock Screen widgets without exposing personal health metrics.
    </td>
    <td width="50%" valign="top">
      <h3>Gym ROI &amp; lagged causality insights</h3>
      Track monthly memberships and cost-per-visit across gyms, separate home sessions from gym sessions, and surface deterministic multi-day patterns such as late bedtimes after 23:00 predicting next-day gym skips or lower RIR quality.
    </td>
  </tr>
</table>

## Five motivating pillars

| Pillar | What it measures | Why it works for busy &amp; ADHD brains |
| --- | --- | --- |
| **Physique** | Protein/macro adherence (Fitatu via HealthKit) + hypertrophy stimulus quality | Connects nutrition directly to muscle stimulus |
| **Strength** | Hard-set ratio (`RIR <= 3`), mechanical tension, MMC, estimated 1RM | Rewards quality working sets instead of junk volume |
| **Longevity** | Sleep duration, bedtime regularity (`<= 23:00`), HRV/RHR, daily NEAT steps | Links daily movement and sleep to long-term recovery |
| **Consistency** | Training cadence including 15-min Minimum Viable Sessions + step habits | Keeps momentum alive on low-energy days |
| **Readiness** | Daily mood, energy, stress, and overnight recovery balance | Recommends a lighter session before burnout hits |

## Download

| Channel | Tag | What you get |
| --- | --- | --- |
| **Stable** | [`latest` / `stable`](https://github.com/vladyslawwww/bio-coach/releases/latest) | SemVer releases (`v0.1.0+`) promoted from soaked `develop` to `main` after full verification pyramid, `SHA256SUMS` checksum manifest, and release app archives |
| **Experimental** | [`experimental`](https://github.com/vladyslawwww/bio-coach/releases?q=exp&expanded=true) | Nightly prereleases (`vX.Y.Z-exp.YYYYMMDDHHMM`) from `develop` with an iOS Simulator archive + `SHA256SUMS` |

Verify any downloaded release archive before running:

```bash
shasum -a 256 -c SHA256SUMS
```

- **iPhone Simulator (Apple silicon):** Unzip `BioCoachIOS-simulator-arm64.zip` and drag `BioCoachIOS.app` onto a booted iPhone Simulator.
- **Physical iPhone &amp; Apple Watch:** Follow the signing guide in [docs/getting-started.md](docs/getting-started.md#install-an-experimental-build).

## Architecture

Bio-Coach enforces a strict acyclic Swift 6 monorepo ([monorepo.json](monorepo.json)) with zero external SwiftPM dependencies. See the auto-generated API and dependency map in [docs/architecture/generated-map.md](docs/architecture/generated-map.md).

```mermaid
flowchart LR
    Sources["HealthKit, Fitatu, Watch, Calendar, Manual"] --> Sync["BioCoachSync (Dedup)"]
    Sync --> Persist["BioCoachPersistence (On-device SwiftData)"]
    Persist --> Analytics["BioCoachAnalytics (5 Pillars + Hypertrophy + Causality)"]
    Analytics --> Coach["BioCoachCoach (BYOK AI Harness + Tool Calling + Keychain)"]
    Analytics --> Apps["BioCoachIOS / BioCoachWatch"]
    Coach --> Apps
```

## Build and verify

```bash
# 1. Clone and install the macOS developer toolchain
git clone https://github.com/vladyslawwww/bio-coach.git
cd bio-coach
brew bundle --file=Brewfile

# 2. Install git hooks, generate BioCoach.xcodeproj, and run the full verification pyramid
./scripts/bootstrap.sh
```

To boot `BioCoachIOS` in the iOS Simulator (accept Xcode's license once):

```bash
sudo xcode-select -s /Applications/Xcode.app
sudo xcodebuild -license accept
./scripts/verify-ios-app.sh
```

### Deterministic verification pyramid

Every commit and PR passes local-to-CI parity gates via `./scripts/check.sh --changed` (fast) and `./scripts/check.sh --all` (full):

| Layer | Gates |
| --- | --- |
| **Architecture &amp; Hygiene** | Monorepo DAG + cycle check, symbol uniqueness + clone detector, context budget, docs drift, docs freshness, unslop linter |
| **Security &amp; Supply Chain** | Secret/ATS/privacy/workflow scan, deterministic dependency &amp; SPDX license analyzer (`specs/license-policy.json`), GitHub Dependency Review, Dependabot |
| **Swift 6 &amp; Quality** | SwiftFormat (`0.64.7` pinned), SwiftLint strict, Swift 6 strict concurrency typecheck, unit/property/integration/regression suites, latency perf budgets, scientific code metrics, TLA+/BFS formal verification, >=80% mutation kill gate, XcodeGen + iOS build |
| **Release Automation** | Deterministic SemVer engine (`scripts/release-version.sh`), nightly experimental builds, cross-lab reviewed `develop` to `main` promotion, auto-tagged `stable` and `latest` releases |

## Bring your own AI agent

Contributors can point **OpenCode**, **Codex**, **Antigravity**, **Claude Code**, **T3 Code**, or **Cursor** directly at this repository. All harnesses load one canonical instruction file ([AGENTS.md](AGENTS.md)) and one skills directory (`.agents/skills/`):

| Harness | Auto-loaded config | Extra setup |
| --- | --- | --- |
| **OpenCode** | `opencode.json`, `AGENTS.md`, `.opencode/skills/` | None |
| **Codex** | `.codex/config.toml`, `AGENTS.md`, `.codex/skills/` | None |
| **Antigravity** | `.agent/rules/biocoach.md`, `AGENTS.md`, `.agent/skills/` | None |
| **Claude Code** | `CLAUDE.md` (`@AGENTS.md`), `.claude/settings.json`, `.claude/skills/` | Allow repo hooks |
| **T3 Code** | `AGENTS.md`, `.agents/skills/`, `device_*` and `pull_request_*` tools | None |

1. Run `brew bundle --file=Brewfile && ./scripts/bootstrap.sh`.
2. Claim a ready issue (`gh issue list --label "status:ready" --label "agent:claimable"`) via `./scripts/issue-handoff.sh claim <N>`.
3. Verify with `./scripts/check.sh --all` and open a signed PR targeting `develop`.

## Documentation

- **Start here:** [docs/README.md](docs/README.md) &middot; [docs/getting-started.md](docs/getting-started.md) &middot; [SCOPE.md](SCOPE.md) &middot; [GLOSSARY.md](GLOSSARY.md)
- **Architecture &amp; ADRs:** [docs/architecture/generated-map.md](docs/architecture/generated-map.md) &middot; [docs/architecture/00-overview.md](docs/architecture/00-overview.md) &middot; [docs/decisions/README.md](docs/decisions/README.md)
- **Quality &amp; GitOps:** [docs/trust-pyramid.md](docs/trust-pyramid.md) &middot; [docs/testing-guide.md](docs/testing-guide.md) &middot; [docs/gitops-workflow.md](docs/gitops-workflow.md) &middot; [docs/automation-queues.md](docs/automation-queues.md)
- **Design &amp; Harnesses:** [docs/design/spindle.md](docs/design/spindle.md) &middot; [docs/design/audhd-ux-and-apple-hig.md](docs/design/audhd-ux-and-apple-hig.md) &middot; [docs/harness-compatibility.md](docs/harness-compatibility.md) &middot; [docs/app-verification.md](docs/app-verification.md)

## License

Released under the [MIT License](LICENSE). Third-party dependency and SPDX license rules are enforced mechanically via [specs/license-policy.json](specs/license-policy.json) and [scripts/license-dep-audit.sh](scripts/license-dep-audit.sh). See [CONTRIBUTING.md](CONTRIBUTING.md) to get involved.
