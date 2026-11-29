# ADR-0007: Tiered model hierarchy, quota-aware routing, and automated fallback

- **Status:** Accepted
- **Date:** 2026-11-28
- **Decided by:** Project owner

## Context
Bio-Coach runs across Antigravity and Codex subscriptions, OpenCode free cloud limits, and local Mac MLX models. Using high-burn models (such as Astra or Carbon) on small slices wastes quota, while using weak models for specs or review lowers quality.

## Decision
1. Encode a 4-tier model hierarchy in `specs/model-hierarchy.json` and route via `./scripts/model-router.sh`:
   - **Tier 1 (Spec, Analysis, Slicing, Vision/Computer-Use, Senior Orchestrator):** Cost-reasonable SOTA subscription models (`gemini-4-neon`, `gpt-6.2-sol`, `claude-opus-5-5`). High-burn models (`gpt-6.2-astra`, `carbon`) are excluded.
   - **Tier 2 (Issue Orchestrator fallback):** `claude-sonnet-5-5`, `gpt-6.1-terra`.
   - **Tier 3 (Cross-Model Reviewer & UAT):** Higher or equal capability tier than the implementer, **never the same model**, preferring a different lab.
   - **Tier 4 (Slice Implementers):** Match slice size and spec detail to model cost: `size:xs` starts with local Mac MLX (`omlx/Inkling-2-Mini-oQ4e-mtp`) and free OpenCode models (`deepseek-v4.1-flash-free`, `flint-40b-free`, `gpt-oss-120b`); `size:s` uses `gpt-6-luna` / `gemini-3.8-flash`; `size:m` uses `claude-sonnet-5-5` or SOTA.
2. **Mandatory model + harness signing:** Every commit and PR must include `Agent-Model:` and `Agent-Harness:` trailers so same-model self-review is mechanically rejected.
3. **Automated quota fallback:** When any provider hits a quota or rate limit, orchestrators immediately move to the next eligible model in `./scripts/model-router.sh` without blocking.
4. **Benchmark freshness:** Refresh `specs/model-hierarchy.json` capability and cost tiers every 14 days using `artificialanalysis.ai`.

## Consequences
- Maximizes total throughput across free, local, and subscription quotas without blocking on one provider.
- Smaller models receive smaller, tightly specified slices with higher-tier cross-lab reviewers.
