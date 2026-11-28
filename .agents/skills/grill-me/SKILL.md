---
name: grill-me
description: Business-system requirements interview with the Product Owner. Interviews strictly on user outcomes, observable behavior, ADHD experience, and outcome trade-offs; never asks implementation questions.
disable-model-invocation: true
---

# Grill me (Product Owner requirements interview)

The human is the **Product Owner** and will never review code or PRs ([ADR-0006](../../../docs/decisions/ADR-0006-zero-human-code-review-autonomous-pipeline.md)).

## Hard boundary: outcomes only, zero implementation questions

- **NEVER ask the Product Owner about:** Swift frameworks, package boundaries, database schemas, protocols, caching, naming conventions, state management, or internal algorithms. Agents decide those themselves from `SCOPE.md`, `GLOSSARY.md`, `monorepo.json`, and `docs/decisions/`.
- **ONLY ask the Product Owner about:**
  - Desired user outcomes and observable behavior ("What should happen when you log a 15-min workout on an exhausted day?").
  - ADHD UX feel and friction limits (tap count, motivation tone, forgiveness behavior, notifications).
  - Genuine **outcome trade-offs** where two valid product behaviors disagree (present 2 to 3 concrete options with a clear recommendation).
  - Edge-case user behavior (empty state, offline state, missing Fitatu/HealthKit data, undo/delete expectations).

## Procedure

1. Read `SCOPE.md`, `GLOSSARY.md`, `specs/feature-map.json`, and `docs/decisions/README.md` first so you never re-ask settled product decisions.
2. Walk systematically through every unresolved behavioral branch, asking 1 to 3 concise outcome-focused questions at a time with a recommended default.
3. Do NOT write code during this skill. Stop once every observable behavior and trade-off is resolved, then run `to-spec` to draft the formal `type:spec` GitHub Issue with numbered Feature Acceptance Criteria (`FAC-1`, `FAC-2`, ...).
