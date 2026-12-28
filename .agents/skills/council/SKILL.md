---
name: council
description: Cost-efficient cross-lab LLM Council for hard architectural, UX, or algorithm decisions. Independent proposals, blind anonymous ranking, and chairman synthesis into an ADR or HTML pitch brief.
---

# Council (cost-efficient cross-lab decision ranking)

Use ONLY for hard, costly-to-reverse decisions (architecture pivots, correlation algorithm trade-offs, AuDHD UX trade-offs). Do NOT waste council quota on routine vertical slices.

## Procedure

1. **Select 2 to 3 distinct-lab models:**
   ```bash
   ./scripts/model-router.sh --role council
   ```
   Pick 2 (budget mode) or 3 (high-stakes mode) models from different labs (for example, `antigravity/gemini-4-neon`, `codex/gpt-6.2-sol`, `antigravity/claude-opus-5-5`). Fall back automatically on quota limits.
2. **Stage 1: Independent proposals (parallel `delegate_task`):**
   Send the exact same problem statement, constraints, and `SCOPE.md` boundaries to each council model in parallel. Ask each for a concise proposal (< 300 words): recommended option, concrete trade-offs, failure modes, and maintainability impact.
3. **Stage 2: Blind anonymous peer ranking:**
   Strip all model/lab names (`Proposal A`, `Proposal B`, `Proposal C`). Send all anonymized proposals to each model (or to a Tier 1/2 judge panel in budget mode) to rank `1 > 2 > 3` with one-line technical justification for each rank.
4. **Stage 3: Chairman synthesis:**
   Synthesize the winning option plus any fatal edge cases surfaced by dissenting proposals.
   - If the decision is purely technical and durable -> record an ADR via `record-adr`.
   - If the decision involves a Product Owner outcome trade-off -> publish a single-file mobile-friendly HTML comparison brief via `publish-brief` and share the copiable link (never a wall of Markdown).
