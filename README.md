# Bio-Coach

**An open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) agentic control plane for health, strength training, and longevity, built for busy and ADHD brains.**

Bio-Coach connects strength training (**RIR**, **Mind-Muscle Connection**, **mechanical tension**, and ADHD-friendly **Minimum Viable Sessions**), daily **NEAT/steps**, **calories and macros** (via **Fitatu -> Apple HealthKit** sync and import), **sleep and health markers**, **mood/energy/stress**, and **Gym Membership ROI** into five deterministic motivating scores (**Physique, Longevity, Strength, Consistency, Readiness**), a lagged **correlation and causality engine** (for example, *bedtime after 23:00 -> next-day gym skip rate and RIR drop*), and **BYO-Subscription AI coaching**.

## Architecture

- **100% Native Swift 6 + SwiftUI** across iOS 18+, watchOS 11+, and macOS 15+ (`project.yml` via **XcodeGen**, zero hand-edited `.xcodeproj` files).
- **Local-First and Private:** `SwiftData` with private iCloud `CloudKit` sync. Every core score, chart, and tracker works offline with zero third-party backend.
- **BYO-Subscription AI Coaching:** On-device Apple Foundation Models, BYOK API keys (Anthropic, OpenAI, Gemini in Keychain), or optional `BioCoachMacBridge` menu bar companion using your Mac's existing CLI subscriptions (`claude`, `codex`) over LAN or Tailscale.
- **Modular SwiftPM Core (`Packages/`):**
  - `BioCoachDomain`: Pure Swift 6 value types and validation invariants (zero UI or IO imports).
  - `BioCoachAnalytics`: Deterministic 5-pillar scoring and lagged causality engine.
  - `BioCoachSync`: HealthKit, Fitatu, and manual ingestion protocols with deduplication.
  - `BioCoachCoach`: BYO AI coach protocols and PII redaction.
  - `BioCoachPersistence`: Local-first repository protocols and test doubles.
  - `BioCoachTestSupport`: Seeded deterministic property-testing and shrinking helpers.

## Agent-first repository engineering

This repository is engineered to be built by AI coding agents of any model size, combining practices from **Dex Horthy (HumanLayer)**, **Lauren Tan (`@poteto` / `pstack`)**, **Matt Pocock (`mattpocock/skills`)**, and **Theo Browne (`pingdotgg/t3code`)**. See [docs/trust-pyramid.md](docs/trust-pyramid.md), [docs/testing-guide.md](docs/testing-guide.md), [docs/pipeline-synthesis.md](docs/pipeline-synthesis.md), and [AGENTS.md](AGENTS.md).

## Quickstart

```bash
# 1. Install Homebrew tooling (macOS)
brew install xcodegen swiftlint swiftformat lefthook

# 2. Bootstrap git hooks and generate BioCoach.xcodeproj
./scripts/bootstrap.sh

# 3. Run the full deterministic verification pyramid (incl. property + mutation tests)
./scripts/check.sh --all
```

## Contributing and multi-agent issue protocol

All features are scoped through [SCOPE.md](SCOPE.md) and tracked as vertical-slice GitHub Issues with numbered Acceptance Criteria and `<!-- AGENT-HANDOFF -->` checkpoints. See [CONTRIBUTING.md](CONTRIBUTING.md).
