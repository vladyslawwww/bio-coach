# Bio-Coach

[![CI](https://github.com/vladyslawwww/bio-coach/actions/workflows/ci.yml/badge.svg)](https://github.com/vladyslawwww/bio-coach/actions/workflows/ci.yml)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138.svg)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-iOS%2018%20%7C%20watchOS%2011%20%7C%20macOS%2015-0A84FF.svg)](project.yml)
[![Local-First](https://img.shields.io/badge/Storage-Local--First%20SwiftData%20%2B%20CloudKit-34C759.svg)](docs/decisions/ADR-0002-local-first-swiftdata-cloudkit.md)

An open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) health and gym control plane built for busy and ADHD brains.

Bio-Coach unifies strength training (**RIR**, **Mind-Muscle Connection**, **mechanical tension**, and ADHD-friendly **Minimum Viable Sessions**), daily **NEAT/steps**, **calories and macros** (via **Fitatu -> Apple HealthKit** sync and import), **sleep and recovery markers**, **mood/energy/stress**, and **Gym Membership ROI** into five transparent scores, a deterministic lagged causality engine (for example, late bedtimes after 23:00 predicting next-day gym skips), and **BYO-Subscription AI coaching**.

## Five motivating pillars

| Pillar | What it measures | Why it matters for ADHD brains |
| --- | --- | --- |
| **Physique** | Protein/macro adherence (Fitatu via HealthKit) + hypertrophy stimulus quality | Ties kitchen habits directly to training quality |
| **Strength** | Hard-set ratio (RIR <= 3), mechanical tension, MMC, estimated 1RM | Rewards quality sets instead of junk volume |
| **Longevity** | Sleep duration, bedtime regularity (<= 23:00), HRV/RHR, daily NEAT steps | Connects daily movement and sleep to long-term health |
| **Consistency** | Training cadence including 15-min Minimum Viable Sessions + Gym ROI | Prevents shame-spiral streak resets on low-energy days |
| **Readiness** | Daily mood, energy, stress, and sleep recovery balance | Suggests a lighter session before burnout hits |

## Target architecture overview (planned pipeline)

The diagram below illustrates the target end-to-end runtime pipeline. Dashed arrows mark planned platform adapters and storage wiring (currently `BioCoachPersistence` ships an in-memory actor double while SwiftData + CloudKit and live HealthKit adapters are planned). For the live, CI-verified module dependency graph, source imports, and public API inventory, see [docs/architecture/generated-map.md](docs/architecture/generated-map.md).

```mermaid
flowchart LR
    Sources["HealthKit, Fitatu, Watch, 2-Tap Capture (planned inputs)"] -.->|planned| Sync["BioCoachSync (Dedup)"]
    Sync -.->|planned| Persist["BioCoachPersistence (in-memory actor now; SwiftData + CloudKit planned)"]
    Persist -.->|planned| Analytics["BioCoachAnalytics (5 Pillars + Causality)"]
    Analytics -.->|planned| Coach["BioCoachCoach (PII Redactor + BYO-Sub)"]
    Analytics -.->|planned| Apps["BioCoachIOS / BioCoachWatch / BioCoachMacBridge (scaffolded)"]
    Coach -.->|planned| Apps
```

## Quickstart (humans)

```bash
# 1. Clone and install macOS toolchain via Brewfile
git clone https://github.com/vladyslawwww/bio-coach.git
cd bio-coach
brew bundle --file=Brewfile

# 2. Install git hooks, generate BioCoach.xcodeproj, and run all 15 verification gates
./scripts/bootstrap.sh
```

To build and click through `BioCoachIOS` on the iOS Simulator, accept Xcode's license once and run:

```bash
sudo xcode-select -s /Applications/Xcode.app
sudo xcodebuild -license accept
./scripts/verify-ios-app.sh
```

## Quickstart (bring your own AI agent)

Bio-Coach is engineered so contributors can point **OpenCode**, **Codex**, **Antigravity**, **Claude Code**, **T3 Code**, or **Cursor** at this repo with zero extra setup:

1. **Clone and bootstrap once:** Run `brew bundle --file=Brewfile && ./scripts/bootstrap.sh`. This installs `lefthook` hooks and generates `BioCoach.xcodeproj`.
2. **Pick a claimable GitHub Issue:** List issues labeled `status:ready` and `agent:claimable`, then claim one via `./scripts/issue-handoff.sh claim <issue-number>`.
3. **Point your agent at the repo:** Every supported harness automatically loads [AGENTS.md](AGENTS.md) (via `CLAUDE.md`, `opencode.json`, `.codex/config.toml`, or `.agent/rules/biocoach.md`) and canonical skills in `.agents/skills/`.
4. **Let deterministic gates verify the work:** `./scripts/check.sh --changed` (fast) and `./scripts/check.sh --all` (full trust pyramid: monorepo DAG + cycle check, symbol uniqueness, docs drift, unslop, SwiftFormat, SwiftLint strict, Swift 6 typecheck, unit/property/integration/regression tests, perf budgets, scientific code metrics, TLA+/BFS formal verification, mutation testing, and XcodeGen).
5. **Open a PR targeting `develop`:** Both `main` (stable) and `develop` (experimental) are protected by GitHub Rulesets. Every change flows through a reviewed, CI-passing PR (`issue-<N>-<slug>` -> `develop` -> Release PR -> `main`).

Read [docs/getting-started.md](docs/getting-started.md) for per-harness setup notes and [docs/README.md](docs/README.md) for the full documentation map.

## Documentation map

- **Start here:** [docs/README.md](docs/README.md) | [docs/getting-started.md](docs/getting-started.md) | [SCOPE.md](SCOPE.md) | [GLOSSARY.md](GLOSSARY.md)
- **Live technical diagrams (auto-generated):** [docs/architecture/generated-map.md](docs/architecture/generated-map.md) | [docs/architecture/00-overview.md](docs/architecture/00-overview.md)
- **Engineering & quality:** [docs/trust-pyramid.md](docs/trust-pyramid.md) | [docs/testing-guide.md](docs/testing-guide.md) | [docs/gitops-workflow.md](docs/gitops-workflow.md)
- **Agents & harnesses:** [AGENTS.md](AGENTS.md) | [docs/harness-compatibility.md](docs/harness-compatibility.md) | [docs/app-verification.md](docs/app-verification.md) | [docs/decisions/README.md](docs/decisions/README.md)
