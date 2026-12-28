# ADR-0004: BYO-Subscription & BYOK AI Coaching Architecture

- **Status:** Superseded by [ADR-0011](ADR-0011-faster-than-a-prompt-ui-and-byok-harness.md)
- **Date:** 2026-11-28

## Context
Users want agentic coaching that explains correlations and motivates without forcing them into another monthly SaaS subscription. iOS sandboxing forbids spawning local CLI subprocesses (like `claude` or `codex`) directly on iPhone.

## Decision
Support three pluggable `CoachProviderProtocol` backends:
1. **On-Device (Default Offline):** Apple Foundation Models / deterministic coaching templates.
2. **BYOK API Keys:** User-supplied Anthropic, OpenAI, or Gemini keys stored exclusively in Keychain via `SecretStoreProtocol`.
3. **Optional Mac Companion Bridge (`Apps/BioCoachMacBridge`):** A lightweight macOS menu bar bridge reachable over LAN or Tailscale that invokes the user's existing CLI subscriptions (`claude`, `codex`) on their MacBook and returns structured `CoachingBriefResponse` JSON.

All external payloads pass through `PrivacyRedactor` and contain aggregated metrics and findings only, never raw HealthKit dumps.

## Consequences
- True BYO-Subscription experience across iPhone and MacBook with zero Bio-Coach cloud servers.
- Deterministic analytics (`BioCoachAnalytics`) remain the source of truth; the LLM narrates and coaches, never invents numbers.
