---
name: to-spec
description: Convert a clarified feature idea into a formal Bio-Coach specification GitHub Issue (`type:spec`) grounded in SCOPE.md, GLOSSARY.md, and existing package boundaries.
disable-model-invocation: true
---

# To-Spec (Feature Specification Author)

## Procedure
1. Verify the feature fits `SCOPE.md`. If the owner asked for something that conflicts, update `SCOPE.md` and continue. ADRs never block a request.
2. Use exact canonical types and names from `GLOSSARY.md`.
3. Draft a concise spec containing:
   - **Problem & ADHD User Value**
   - **Non-Goals** (explicitly excluded work)
   - **Affected Packages & Surfaces** (per `AGENTS.md` dependency DAG)
   - **Domain Model / Protocol Changes**
   - **Deterministic Verification & Edge Cases**
   - **Proposed Vertical Slices** (ordered thin tracer bullets)
4. File the spec as a GitHub Issue with labels `type:spec` and `status:triage` (or update the existing spec issue).
5. Recommend running `to-issues` to decompose the approved spec into claimable slices.
